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
    let traces: [Trace]
  }
  static func main() throws {
    let cases = try JSONDecoder().decode(
      Cases.self, from: Data(contentsOf: URL(fileURLWithPath: "test-fixtures/cases.json")))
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
    precondition(!cases.traces.isEmpty, "Missing lesson traces")
    var seenTraces = Set<[String]>()
    for path in cases.traces {
      let key = [path.task.rawValue] + path.events
      let isNew = seenTraces.insert(key).inserted
      precondition(isNew, "Duplicate lesson trace: \(path.id)")
      var lesson = Lesson(path.task, live: true)
      var completions = 0
      for event in path.events {
        let wasCompleted = lesson.completed
        switch event {
        case "flip": lesson.apply(.flip)
        case "mute", "unmute": lesson.apply(.mic)
        case "open", "close": lesson.apply(.camera)
        case "keep_off": lesson.notePreference("保持关闭")
        default: preconditionFailure("Unknown event '\(event)' in \(path.id)")
        }
        if !wasCompleted && lesson.completed { completions += 1 }
      }
      let state = lesson.completed ? "done" : lesson.video
      precondition(
        state == path.expected.state && completions == path.expected.settlements, path.id)
    }
    print("Passed \(cases.traces.count) lesson traces.")
    for topic in [Topic.flip, .recover] {
      var practice = Lesson(topic)
      precondition(practice.target == (topic == .flip ? .flip : .camera))
      if !practice.on { practice.apply(.camera) }
      for action in [Control.mic, .flip, .camera, .mic, .camera] {
        practice.apply(action)
        precondition(practice.target == (practice.on ? .flip : .camera))
      }
      practice.notePreference("保持关闭")
      precondition(practice.target == .camera)
      practice.apply(.camera)
      precondition(practice.target == nil)
      let context = TutorContext(lesson: practice, swapped: false, speaker: true,
                                 effect: false, lastAction: nil)
      precondition(context.keepCameraOff == true && context.target == nil)
      precondition(context.camera?.contains("后置") == true)
      practice.notePreference("继续练习")
      precondition(practice.target == .camera)
    }
    precondition(Topic.allCases == [.dial, .flip, .recover, .free])
    precondition(Topic.allCases.filter(\.startsInCall) == [.flip, .recover])
    var connected = Lesson(.dial)
    precondition(!connected.completed && !connected.live && connected.target == .hang)
    let call = TutorContext(lesson: connected, swapped: false, speaker: true,
                            effect: false, lastAction: nil)
    precondition(call.target == "hang" && call.screen == "模拟视频通话中")
    for action in [Control.mic, .flip, .flip, .camera] {
      connected.apply(action)
      precondition(!connected.completed && connected.target == .hang)
    }
    connected.apply(.hang)
    precondition(connected.completed && connected.target == nil && connected.resultTitle == "已完成")
    let result = TutorContext(lesson: connected, swapped: false, speaker: true,
                              effect: false, lastAction: nil)
    precondition(result.screen == "练习完成" && result.target == nil && result.controls == nil)
    for topic in [Topic.flip, .recover, .free] {
      var earlyExit = Lesson(topic)
      earlyExit.apply(.hang)
      precondition(!earlyExit.completed && earlyExit.resultTitle == "通话已结束")
    }
    var payment = PaymentLesson(kind: .scan)
    precondition(!payment.apply(.confirm) && !payment.apply(.finish))
    precondition(payment.apply(.plus) && payment.apply(.scan))
    precondition(payment.apply(.back) && !payment.apply(.detected))
    precondition(payment.apply(.plus) && payment.apply(.scan) && payment.apply(.detected))
    precondition(TutorContext(payment: payment).target?.contains("10元") == true)
    var example = payment
    example.enter("1")
    precondition(example.canPay && !example.shouldGuideToPay)
    example.enter("0")
    precondition(example.formattedAmount == "10.00" && example.shouldGuideToPay)
    precondition(example.apply(.pay) && example.step == .confirm)
    for key in ["delete", ".", ".", "0", "0", "7"] { payment.enter(key) }
    precondition(payment.amount == "0.00" && !payment.apply(.pay))
    payment.enter("delete")
    payment.enter("1")
    precondition(payment.formattedAmount == "0.01" && payment.apply(.pay))
    precondition(payment.apply(.back) && payment.amount == "0.01")
    precondition(payment.apply(.back) && payment.amount.isEmpty)
    precondition(payment.apply(.plus) && payment.apply(.scan) && payment.apply(.detected))
    for key in ["0", "0", "4", "2", "6", ".", "7"] { payment.enter(key) }
    precondition(payment.formattedAmount == "426.70")
    let payContext = try TutorInput.guide.instructions(prompt: "test", context: TutorContext(payment: payment))
    precondition(!payContext.contains("426") && payContext.contains(PaymentLesson.recipient))
    precondition(payment.apply(.pay) && payment.apply(.confirm) && !payment.apply(.confirm))
    precondition(payment.apply(.processed) && payment.apply(.finish) && payment.apply(.settle))
    precondition(payment.step == .complete && !payment.apply(.back))
    print("Passed simulated scan, amount, confirmation, cancellation and completion checks.")

    var wallet = PaymentLesson(kind: .code)
    precondition(wallet.apply(.plus) && !wallet.apply(.scan))
    precondition(TutorContext(payment: wallet).target?.contains("收付款") == true)
    precondition(wallet.apply(.wallet) && !wallet.apply(.present))
    precondition(wallet.apply(.acknowledge))
    precondition(TutorContext(payment: wallet).target == "等待机器扫码完成就可以啦")
    precondition(wallet.apply(.back))
    precondition(wallet.apply(.plus) && wallet.apply(.wallet))
    precondition(wallet.step == .warning && wallet.amount.isEmpty)
    precondition(wallet.apply(.acknowledge) && !wallet.apply(.pay))
    precondition(wallet.apply(.present) && wallet.apply(.processed))
    precondition(wallet.apply(.finish) && wallet.apply(.settle))
    precondition(wallet.step == .complete && !wallet.apply(.present))
    print("Passed payment code safety, restart, and merchant scan checks.")

    var packet = PacketLesson()
    precondition(packet.chatStep == .inbox && !packet.apply(.open) && !packet.apply(.pay))
    precondition(TutorContext(packet: packet).target == DialStep.inbox.target)
    precondition(packet.apply(.selectDaughter) && packet.apply(.expand))
    precondition(TutorContext(packet: packet).target?.contains("红包") == true)
    precondition(packet.apply(.collapse) && packet.apply(.back) && packet.step == .inbox)
    precondition(packet.apply(.selectDaughter) && packet.apply(.expand) && packet.apply(.open))
    precondition(!packet.apply(.pack) && !packet.apply(.delivered))
    precondition(packet.apply(.editAmount))
    var packetExample = packet
    precondition(TutorContext(packet: packetExample).target?.contains("100元") == true)
    for key in ["1", "0"] {
      packetExample.enter(key)
      precondition(packetExample.canPack && !packetExample.shouldGuideToConfirm)
    }
    packetExample.enter("0")
    precondition(packetExample.input.formatted == "100.00" && packetExample.shouldGuideToConfirm)
    precondition(packetExample.apply(.endInput) && packetExample.apply(.pack))
    for (text, overLimit) in [("199.99", false), ("200", false), ("200.00", false),
                               ("200.01", true), ("500", true), ("99999.99", true)] {
      var sample = packet
      for digit in text { sample.enter(String(digit)) }
      precondition(sample.exceedsLimit == overLimit && sample.canPack != overLimit)
      if overLimit {
        precondition(!sample.apply(.pack) && sample.step == .amount)
        precondition(sample.input.amount == text)
        precondition(TutorContext(packet: sample).target?.contains("退格") == true)
        precondition(sample.apply(.endInput) && !sample.apply(.pack) && sample.step == .form)
        precondition(sample.apply(.editGreeting) && !sample.apply(.pack) && sample.step == .greeting)
      } else {
        precondition(sample.apply(.pack) && sample.step == .confirm)
      }
    }
    for key in ["0", ".", "0", "0"] { packet.enter(key) }
    precondition(!packet.apply(.pack))
    packet.enter("delete")
    packet.enter("1")
    precondition(packet.apply(.endInput) && packet.input.formatted == "0.01")
    precondition(packet.apply(.editGreeting))
    packet.setGreeting("  ")
    precondition(packet.message == PacketLesson.greetingPlaceholder)
    packet.setGreeting("你好")
    packet.select(.bloom)
    precondition(packet.apply(.pack) && packet.apply(.back) && packet.message == "你好")
    precondition(packet.cover == .bloom && packet.input.formatted == "0.01")
    precondition(packet.apply(.editAmount))
    for key in ["delete", "delete", "delete", "6", "8", ".", "5"] { packet.enter(key) }
    precondition(packet.input.formatted == "68.50" && packet.apply(.pack))
    let details = try TutorInput.guide.instructions(prompt: "", context: TutorContext(packet: packet))
    precondition(!details.contains("68.5") && !details.contains("你好"))
    precondition(packet.apply(.pay) && !packet.apply(.pay) && !packet.apply(.back))
    precondition(!packet.apply(.settle) && packet.apply(.delivered) && packet.chatStep == .tools)
    precondition(packet.delivered && packet.apply(.hideTools) && packet.chatStep == .chat)
    precondition(packet.apply(.settle) && packet.step == .complete)
    precondition(packet.greeting.isEmpty && packet.input.amount.isEmpty && !packet.apply(.settle))
    print("Passed packet inbox, chat, edits, privacy, confirmation, delivery and completion checks.")

    var recovery = Lesson(.recover)
    recovery.setSource(live: true)
    precondition(recovery.live && !recovery.on)
    recovery.apply(.camera)
    recovery.apply(.flip)
    recovery.setSource(live: false)
    precondition(!recovery.live && recovery.rear && !recovery.completed)
    let steps: [DialStep] = [.inbox, .chat, .tools, .confirm]
    precondition(Set(steps.map { TutorContext(topic: .dial, step: $0).target }).count == 4)
    var free = Lesson(.free)
    for action in [Control.flip, .flip, .flip, .camera, .mic, .camera, .flip] {
      free.apply(action)
      precondition(!free.completed && free.target == nil)
    }
    for q in [
      "", "  ", "123 4567 8901", "１３８－００００－００００", "a@b.c", String(repeating: "字", count: 121),
    ] {
      precondition(!TutorInput.valid(q))
    }
    print("Passed practice context, privacy and question checks.")

    let done: [String: Any] = ["type": "response.done", "response": ["status": "completed"]]
    let chunk = Data(repeating: 1, count: 4800)
    let audio: [String: Any] = ["type": "response.audio.delta", "delta": chunk.base64EncodedString()]
    let fragment: [String: Any] = ["type": "response.audio_transcript.delta", "delta": "A"]
    var voice = QwenTurn(input: .voice(chunk))
    for event in [audio, fragment, ["type": "response.audio.done"], done] {
      let pending = try voice.accept(event)
      precondition(pending.isEmpty && !voice.finished)
    }
    let released = try voice.accept(["type": "conversation.item.input_audio_transcription.completed",
                                     "transcript": "下一步？"])
    precondition(released.count == 3 && voice.finished && voice.caption == "A")
    guard case .audio(let pcm) = released.last else { fatalError("Missing held audio") }
    precondition(pcm == chunk)

    precondition(TutorInput.introduction.automatic && TutorInput.introduction.mode == .introduction)
    precondition(TutorInput.guide.mode == .guidance && TutorInput.redirect("搜索").mode == .guidance)
    precondition(!TutorInput.voice(chunk).automatic)
    for transcript in ["", "   ", "0000-0000"] {
      var failed = QwenTurn(input: .voice(chunk))
      _ = try failed.accept(audio)
      _ = try failed.accept(fragment)
      do {
        _ = try failed.accept(["type": "conversation.item.input_audio_transcription.completed",
                               "transcript": transcript])
        preconditionFailure("Invalid transcript released a reply")
      } catch QwenTurn.Invalid.unheard {
        precondition(transcript.trimmingCharacters(in: .whitespaces).isEmpty)
      } catch QwenTurn.Invalid.question {
        precondition(transcript == "0000-0000")
      }
    }
    var unheard = QwenTurn(input: .voice(chunk))
    do {
      _ = try unheard.accept(["type": "conversation.item.input_audio_transcription.failed"])
      preconditionFailure("Failed transcription accepted")
    } catch QwenTurn.Invalid.unheard {}
    var opening = QwenTurn(input: .introduction)
    // Stream more than the regular 20-second limit in chunks below the socket message cap.
    let section = Data(count: 48_000 * 7)
    for _ in 0..<3 {
      let streamed = try opening.accept([
        "type": "response.audio.delta", "delta": section.base64EncodedString(),
      ])
      guard case .audio(let introPCM) = streamed.first else { fatalError("Missing opening audio") }
      precondition(introPCM == section)
    }
    _ = try opening.accept(fragment)
    _ = try opening.accept(["type": "response.audio.done"])
    _ = try opening.accept(done)
    precondition(opening.finished)

    var guide = QwenTurn(input: .guide)
    let first = try guide.accept(fragment)
    let partial = try guide.accept(audio)
    precondition(first.count == 1 && partial.count == 1 && !guide.finished)
    _ = try guide.accept(["type": "response.audio_transcript.done", "transcript": "AB"])
    _ = try guide.accept(["type": "response.audio.done"])
    _ = try guide.accept(done)
    precondition(guide.finished && guide.caption == "AB")
    let feedback = TutorInput.feedback(.unheard)
    precondition(feedback.mode == .feedback && !feedback.automatic)
    let inbox = TutorContext(topic: .dial, step: .inbox)
    let callFeedback = try feedback.instructions(prompt: "test", context: call)
    let inboxFeedback = try feedback.instructions(prompt: "test", context: inbox)
    precondition(callFeedback == inboxFeedback && callFeedback.contains(VoiceIssue.unheard.rawValue))
    let guidance = try TutorInput.guide.instructions(prompt: "test", context: inbox)
    precondition(guidance.contains(inbox.screen) && !inboxFeedback.contains(inbox.screen))
    var retry = QwenTurn(input: feedback)
    let draft: [String: Any] = ["type": "response.text.done", "text": "draft"]
    for event in [draft, fragment, audio, ["type": "response.audio_transcript.done", "transcript": "AB"],
                  ["type": "response.audio.done"]] {
      let pending = try retry.accept(event)
      precondition(pending.isEmpty && !retry.finished)
    }
    var failedRetry = retry
    do {
      _ = try failedRetry.accept(["type": "response.done", "response": ["status": "failed"]])
      preconditionFailure("Failed feedback must leave the local fallback as the only reply")
    } catch QwenTurn.Invalid.event {}
    let reply = try retry.accept(done)
    guard retry.finished, reply.count == 2, case .caption("AB") = reply.first,
      case .audio(let retryPCM) = reply.last, retryPCM == chunk
    else { fatalError("Expected one final feedback caption and matching audio") }
    var textOnly = QwenTurn(input: feedback)
    let pending = try textOnly.accept(draft)
    let final = try textOnly.accept(done)
    guard pending.isEmpty, final.count == 1, case .caption("draft") = final.first
    else { fatalError("Expected one text-only feedback caption") }
    print("Passed single feedback, interrupted feedback and text-only feedback checks.")
    var text = QwenTurn(input: .guide)
    _ = try text.accept(["type": "response.text.done", "text": "T"])
    _ = try text.accept(done)
    precondition(text.finished && text.caption == "T")
    let invalidEvents: [[String: Any]] = [
      ["type": "response.done", "response": ["status": "cancelled"]],
      ["type": "response.audio.delta", "delta": "***"],
      ["type": "response.audio.delta", "delta": Data(count: 960_002).base64EncodedString()],
      ["type": "error"],
    ]
    for event in invalidEvents {
      var invalid = QwenTurn(input: .guide)
      do {
        _ = try invalid.accept(event)
        preconditionFailure("Unexpected Qwen event accepted")
      } catch QwenTurn.Invalid.event {}
    }
    print("Passed Qwen transcript, PCM, response status and invalid event checks.")
  }
}
