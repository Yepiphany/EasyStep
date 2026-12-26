import Foundation

@main struct CheckCore {
  struct Cases: Decodable {
    struct Trace: Decodable {
      struct Expected: Decodable {
        var state: String
        var settlements: Int
      }
      let id: String
      var task: Topic
      var events: [String]
      var expected: Expected
    }
    struct IntentCase: Decodable {
      let id: String
      let request: Question
      let expectedResponse: [String: Intent]
    }
    struct ProtocolCase: Decodable {
      let id, requestRef, event, raw, expectedDecision: String
      let expectedLevelFromReply: Int
    }
    let intentCases: [IntentCase]
    let protocolCases: [ProtocolCase]
    let traces: [Trace]
  }
  static func main() throws {
    let cases = try JSONDecoder().decode(
      Cases.self, from: Data(contentsOf: URL(fileURLWithPath: "research/easystep-ai/cases.json")))
    for item in cases.intentCases {
      let q = item.request
      let tag = item.expectedResponse["intent"]!
      precondition(q.valid && q.guarded(tag) == tag, item.id)
      let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(q)) as! [String: Any]
      precondition(Set(json.keys) == Set(["task", "video", "muted", "last", "question", "level"]))
    }
    for reply in cases.protocolCases {
      let q = cases.intentCases.first { $0.id == reply.requestRef }!.request
      let tag = Question.parse(Data(reply.raw.utf8)).flatMap(q.guarded)
      // A task change or cancellation advances the request ticket. An expired request has no tag.
      let current = ["ok", "timeout"].contains(reply.event) ? 1 : 2
      let decision = ReplyDecision.resolve(
        reply.event == "timeout" ? nil : tag, requested: 1, current: current,
        active: reply.event != "exit")
      var level = 0
      let result: String
      switch decision {
      case .drop: result = "drop"
      // The historical protocol fixtures label all non-actionable replies "local_menu".
      case .unavailable: result = "local_menu"
      case .answer(let intent):
        var lesson = Lesson(Topic(rawValue: q.task)!)
        lesson.on = !q.video.hasPrefix("off_")
        lesson.rear = q.video.hasSuffix("rear")
        lesson.muted = q.muted
        lesson.last = q.last
        result = intent == .outside ? "scope_only" : "accept"
        level = lesson.answer(intent).level
        precondition(lesson.video == q.video && lesson.muted == q.muted, reply.id)
      }
      precondition(
        result == reply.expectedDecision && level == reply.expectedLevelFromReply, reply.id)
    }
    print(
      "Passed \(cases.intentCases.count) local intent contracts and \(cases.protocolCases.count) injected protocol cases."
    )
    var meter = Stability()
    var t = 0.0
    for (rate, label) in [(0.1, "手机转动较小"), (0.3, "手机略有转动"), (0.7, "手机正在转动")] {
      var text = ""
      for _ in 0..<10 {
        t += 0.05
        text = meter.sample(x: rate, y: 0, z: 0, time: t)
      }
      precondition(text == label)
    }
    precondition(meter.sample(x: 0, y: 0, z: 0, time: t + 1) == "测量中")
    print("Passed 4 synthetic motion checks.")
    // Reuse the camera and completion traces from the original fixture.
    let paths = cases.traces.filter {
      ["front", "rear", "off_front", "off_rear", "done"].contains($0.expected.state)
    }
    for path in paths {
      var lesson = Lesson(path.task, live: true)
      var completions = 0
      for event in path.events {
        let wasCompleted = lesson.completed
        switch event {
        case "flip": lesson.apply(.flip)
        case "mute", "unmute": lesson.apply(.mic)
        case "open", "close": lesson.apply(.camera)
        case "keep_off": _ = lesson.answer(.stay_off)
        default: continue
        }
        if !wasCompleted && lesson.completed { completions += 1 }
      }
      let state = lesson.completed ? "done" : lesson.video
      precondition(
        state == path.expected.state && completions == path.expected.settlements, path.id)
    }
    print("Passed \(paths.count) lesson traces.")
    for raw in [
      #"{"intent":"restore","intent":"outside"}"#, #"{"intent":"flip"}"#,
      #"{"intent":"restore","action":"camera"}"#, "invalid",
    ] {
      precondition(Question.parse(Data(raw.utf8)) == nil)
    }
    for tag in Intent.allCases {
      precondition(Question.parse(Data("{\"intent\":\"\(tag.rawValue)\"}".utf8)) == tag)
    }
    for topic in [Topic.flip, .recover] {
      var practice = Lesson(topic)
      precondition(practice.guidance?.mark == (topic == .flip ? .flip : .camera))
      if !practice.on { practice.apply(.camera) }
      for action in [Control.mic, .flip, .camera, .mic, .camera] {
        practice.apply(action)
        precondition(practice.guidance?.level == 3)
        precondition(practice.guidance?.mark == (practice.on ? .flip : .camera))
      }
      _ = practice.answer(.stay_off)
      precondition(practice.guidance?.mark == .camera)
      practice.apply(.camera)
      precondition(practice.guidance?.mark == nil)
    }
    print("Passed automatic cue targets and privacy checks.")
    var free = Lesson(.free)
    precondition(free.on && !free.rear && free.guidance == nil)
    for action in [Control.flip, .flip, .flip, .camera, .mic, .camera, .flip] {
      free.apply(action)
      precondition(!free.completed && free.guidance == nil)
    }
    let freeQuestion = Question("静音了吗？", free)
    precondition(freeQuestion.task == "T3" && freeQuestion.muted && freeQuestion.video == "front")
    precondition(free.answer(.sound_status).line == "麦克风已关，画面不受影响。")
    precondition(free.answer(.show_item).mark == .flip)
    free.apply(.camera)
    precondition(free.answer(.restore).mark == .camera)
    precondition(free.guidance == nil)
    print("Passed free practice and question context checks.")
    var l = Lesson(.recover)
    precondition(l.guidance?.mark == .camera && l.teaching(3).mark == .camera)
    let q = Question("给她看杯子，可别把画面打开。", l)
    precondition(q.guarded(.restore) == nil)
    precondition(Question("我不想让她看见我。", l).guarded(.show_item) == nil)
    precondition(Question("你好", l).guarded(.mute_effect) == nil)
    _ = l.answer(.stay_off)
    precondition(!l.on && l.teaching(3).mark == nil)
    for q in [
      "", "  ", "123 4567 8901", "１３８－００００－００００", "a@b.c", String(repeating: "字", count: 121),
    ] {
      precondition(!Question(q, l).valid)
    }
    print("Passed intent, privacy and input checks.")

    var first = QwenTurn()
    let done: [String: Any] = ["type": "response.done", "response": ["status": "completed"]]
    try first.accept(["type": "response.text.delta", "delta": #"{"intent":"show_"#])
    try first.accept(["type": "response.text.delta", "delta": #"item"}"#])
    try first.accept(done)
    precondition(first.completed && first.input == nil)
    try first.accept(["type": "conversation.item.input_audio_transcription.completed",
                      "transcript": "我想给家人看花。"])
    precondition(first.input == "我想给家人看花。" && Question.parse(Data(first.text.utf8)) == .show_item)
    var speech = QwenTurn()
    let chunk = Data(repeating: 1, count: 4800)
    try speech.accept(["type": "response.audio.delta", "delta": chunk.base64EncodedString()])
    try speech.accept(["type": "response.audio.done"])
    try speech.accept(["type": "response.audio_transcript.done", "transcript": "打开后先看到自己"])
    precondition(speech.audioForLine("打开后先看到自己。") == nil)
    try speech.accept(done)
    precondition(speech.audioForLine("打开后先看到自己。") == chunk)
    precondition(speech.audioForLine("打开后先看到物品。") == nil)
    let invalidEvents: [[String: Any]] = [
      ["type": "response.done", "response": ["status": "cancelled"]],
      ["type": "response.audio.delta", "delta": "***"],
      ["type": "response.audio.delta", "delta": Data(count: 576_002).base64EncodedString()],
      ["type": "conversation.item.input_audio_transcription.failed"],
      ["type": "error"],
    ]
    for event in invalidEvents {
      var invalid = QwenTurn()
      do {
        try invalid.accept(event)
        preconditionFailure("Unexpected Qwen event accepted")
      } catch QwenTurn.Invalid.event {}
    }
    print("Passed Qwen transcript, PCM, response status and invalid event checks.")
  }
}
