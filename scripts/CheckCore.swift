import Foundation

@main struct CheckCore {
  struct Cases: Decodable {
    struct Trace: Decodable {
      struct Expected: Decodable {
        var state: String
        var maxLevel: Int
        var settlements: Int
        var independent: Bool?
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
      case .localMenu: result = "local_menu"
      case .answer(let intent):
        var lesson = Lesson(Topic(rawValue: q.task)!, challenge: true)
        lesson.on = !q.video.hasPrefix("off_")
        lesson.rear = q.video.hasSuffix("rear")
        lesson.muted = q.muted
        lesson.actions = [q.last]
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
    for path in cases.traces {
      var a = Lesson(path.task, challenge: true, live: true)
      var settlements = 0
      for e in path.events {
        let initial = a.end
        switch e {
        case "flip": a.apply(.flip)
        case "mute", "unmute": a.apply(.mic)
        case "open", "close": a.apply(.camera)
        case "L1", "clarify": a.delivered(1)
        case "L2": a.delivered(2)
        case "L3": a.delivered(3)
        case "self_report": a.external = true
        case "keep_off": _ = a.answer(.stay_off)
        case "hangup": a.end = .hung
        case "change_goal": a.end = .changed
        case "limited": a.end = .limited
        case "terminated": a.end = .interrupted
        case "restart": a.end = .restart
        // Only already confirmed media changes and delivered teaching affect the domain model.
        case "busy", "read", "menu", "pause", "resume", "fail", "cancel", "ask", "late", "timeout":
          break
        default: fatalError(e)
        }
        if initial == .active && a.end != .active { settlements += 1 }
      }
      let state =
        a.end == .active
        ? a.video : [.hung, .restart].contains(a.end) ? "unfinished" : a.end.rawValue
      precondition(state == path.expected.state && a.highest == path.expected.maxLevel, path.id)
      precondition(settlements == path.expected.settlements, path.id)
      if let expected = path.expected.independent {
        precondition(expected == a.independent, path.id)
      }
    }
    print("Passed \(cases.traces.count) lesson traces.")
    let list: [Outcome] = [.done, .done, .quit, .done, .limited, .changed, .interrupted, .done]
    let rows = list.enumerated().map { index, end in
      var a = Lesson(.recover, challenge: true, live: true)
      a.start = Date(timeIntervalSince1970: Double(index))
      a.end = end
      a.highest = index == 1 ? 1 : 0
      a.external = index == 7
      return a
    }
    let score = ProgressSummary(rows.reversed())
    precondition(score.total == "2 / 5" && score.first == "1 / 1" && score.repeated == "1 / 4")
    precondition(ProgressSummary([]).total == "暂无记录")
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
      let challenge = Lesson(topic, challenge: true)
      precondition(challenge.guidance?.mark == nil && challenge.guidance?.level == 0)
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
    print("Passed automatic cue targets, privacy and independent challenge checks.")
    var free = Lesson(.free)
    precondition(free.on && !free.rear && free.guidance == nil && !free.eligible)
    for action in [Control.flip, .flip, .flip, .camera, .mic, .camera, .flip] {
      free.apply(action)
      precondition(free.end == .active && free.highest == 0 && free.guidance == nil)
    }
    let freeQuestion = Question("静音了吗？", free)
    precondition(freeQuestion.task == "T3" && freeQuestion.muted && freeQuestion.video == "front")
    precondition(free.answer(.sound_status).line == "麦克风已关，画面不受影响。")
    precondition(free.answer(.show_item).mark == .flip)
    free.apply(.camera)
    precondition(free.answer(.restore).mark == .camera)
    precondition(free.guidance == nil)
    free.end = .quit
    let restoredFree = try JSONDecoder().decode(Lesson.self, from: JSONEncoder().encode(free))
    precondition(restoredFree.topic == .free && restoredFree.result == "已结束")
    precondition(ProgressSummary([restoredFree]).valid.isEmpty)
    print("Passed free practice, question context, history and statistics checks.")
    var l = Lesson(.recover, challenge: true)
    precondition(l.guidance?.level == 0 && l.teaching(3).mark == .camera)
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
    let data = try JSONEncoder().encode(l)
    let stored = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    let allowedFields: Set<String> = [
      "id", "topic", "challenge", "live", "start", "date", "end", "on", "rear", "muted",
      "keepOff", "external", "highest", "actions",
    ]
    precondition(Set(stored.keys) == allowedFields)
    let copy = try JSONDecoder().decode(Lesson.self, from: data)
    precondition(copy.id == l.id && copy.keepOff)
    print(
      "Passed statistics, serialization, 14 stored field names, intent, privacy and input checks.")
  }
}
