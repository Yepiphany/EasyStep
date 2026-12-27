import AVFoundation
import SwiftUI

enum Route { case home, videoLessons, paymentLessons, payment, packet, weChat, call, callEnded, result }
enum Panel {
  case settings, denied, pause, exit, fault
  var coversCamera: Bool { self == .pause || self == .exit || self == .fault || self == .denied }
}

@MainActor @Observable final class Practice {
  var route = Route.home
  var panel: Panel?
  var lesson = Lesson()
  private(set) var packet = PacketLesson()
  private(set) var payment = PaymentLesson(kind: .scan)
  private(set) var selectedTopic = Topic.flip
  private var needsIntroduction = false
  private var reportedConnectionIssue = false
  private(set) var dialStep = DialStep.inbox
  private(set) var chatOpened = Date()
  var large: Bool { didSet { defaults.set(large, forKey: "large") } }
  let defaults: UserDefaults
  let voice = Voice()
  let preview = Preview()
  var busy = false
  var swapped = false
  var speaker = true
  var clean = false
  var motion = false
  private(set) var highlight: Control?
  private(set) var lastReply = ""
  private var lastAction: String?
  var warning = ""
  var notice = ""
  var orbPosition: CGPoint?
  private var accumulated: TimeInterval = 0
  private var runningSince: TimeInterval?
  var ticket = 0
  private var work: Task<Void, Never>?
  private var noticeTask: Task<Void, Never>?
  private var previous: Control?
  private var previousTime = ContinuousClock.now

  init() {
    var prefs = UserDefaults.standard
    #if DEBUG
      if CommandLine.arguments.contains("-isolated") {
        prefs = UserDefaults(suiteName: "EasyStep.tests")!
        prefs.removePersistentDomain(forName: "EasyStep.tests")
      }
    #endif
    defaults = prefs
    large = prefs.bool(forKey: "large")
    voice.onRecording = { [weak self] in self?.submit(recording: $0) }
    voice.onSilence = { [weak self] in self?.feedback(.unheard) }
    voice.onUnavailable = { [weak self] in self?.feedback(.microphone) }
    voice.onInterrupted = { [weak self] in self?.invalidate() }
    voice.onAudioError = { [weak self] in self?.notify("暂时不能播放语音，请稍后再试。") }
  }
  var active: Bool { route == .call && runningSince != nil }
  func callDuration(compact: Bool = false) -> String {
    let now = ProcessInfo.processInfo.systemUptime
    let seconds = Int(accumulated + max(0, now - (runningSince ?? now)))
    let time = String(format: "%02d:%02d", seconds / 60 % 60, seconds % 60)
    if compact && seconds < 3600 { return time }
    return String(format: "%02d:", seconds / 3600) + time
  }
  private var onResults: Bool {
    route == .result || (route == .payment && payment.step == .complete)
      || (route == .packet && packet.step == .complete)
  }
  private var tutorActive: Bool {
    active || route == .weChat || ((route == .payment || route == .packet) && !onResults)
  }
  var mayMeasure: Bool { lesson.live && lesson.on && lesson.rear }
  func notify(_ text: String) {
    noticeTask?.cancel()
    notice = text
    noticeTask = Task {
      try? await Task.sleep(for: .seconds(2.5))
      if !Task.isCancelled { notice = "" }
    }
  }
  func invalidate() {
    ticket += 1
    work?.cancel()
    work = nil
    voice.stop()
    highlight = nil
    lastReply = ""
    warning = ""
  }
  func show(_ p: Panel?) {
    invalidate()
    panel = p
  }
  func dismiss() {
    switch panel {
    case .pause, .exit, .fault: resume()
    case .denied: show(.pause)
    default: show(nil)
    }
  }
  func navigate(_ to: Route) {
    invalidate()
    notice = ""
    panel = nil
    route = to
  }
  func startPayment(_ kind: PaymentLesson.Kind) {
    payment = PaymentLesson(kind: kind)
    startPractice(.payment)
  }

  func startPacket() {
    packet = PacketLesson()
    startPractice(.packet)
  }

  private func startPractice(_ route: Route) {
    navigate(route)
    chatOpened = Date()
    orbPosition = nil
    needsIntroduction = true
    guide()
  }

  func packetStep(_ event: PacketLesson.Event) {
    guard route == .packet, panel == nil else { return }
    if event == .back && packet.step == .inbox {
      navigate(.home)
      return
    }
    guard packet.apply(event) else { return }
    notice = ""
    switch packet.step {
    case .processing, .sentWithTools, .sent: invalidate()
    case .form where packet.exceedsLimit: invalidate()
    default: guide()
    }
  }

  func packetKey(_ key: String) {
    guard route == .packet, packet.step == .amount else { return }
    let wasReady = packet.shouldGuideToConfirm
    let wasOverLimit = packet.exceedsLimit
    packet.enter(key)
    if wasReady != packet.shouldGuideToConfirm || wasOverLimit != packet.exceedsLimit {
      if packet.exceedsLimit { invalidate() } else { guide() }
    }
  }

  func setGreeting(_ text: String) { packet.setGreeting(text) }
  func selectCover(_ cover: PacketLesson.Cover) { packet.select(cover) }

  func payStep(_ event: PaymentLesson.Event) {
    guard route == .payment, panel == nil else { return }
    if event == .back && payment.step == .inbox {
      navigate(.paymentLessons)
      return
    }
    guard payment.apply(event) else { return }
    notice = ""
    switch payment.step {
    case .scanning, .processing, .returned: invalidate()
    default: guide()
    }
  }

  func amountKey(_ key: String) {
    guard route == .payment, payment.step == .amount else { return }
    let wasReady = payment.shouldGuideToPay
    let couldPay = payment.canPay
    payment.enter(key)
    if (!wasReady && payment.shouldGuideToPay) || (couldPay && !payment.canPay) {
      guide()
    } else if wasReady && !payment.shouldGuideToPay {
      invalidate()
    }
  }

  func choose(_ topic: Topic, live: Bool = false) {
    selectedTopic = topic
    chatOpened = Date()
    needsIntroduction = true
    orbPosition = nil
    if topic.startsInCall {
      begin(live: live)
    } else {
      navigate(.weChat)
      goTo(.inbox)
    }
  }
  func goTo(_ step: DialStep) {
    if route == .packet {
      switch step {
      case .inbox: packetStep(.back)
      case .chat: packetStep(packet.step == .inbox ? .selectDaughter : .collapse)
      case .tools: packetStep(.expand)
      case .confirm: break
      }
      return
    }
    guard route == .weChat, panel == nil else { return }
    notice = ""
    dialStep = step
    guide()
  }
  func confirmVideo() {
    guard route == .weChat, dialStep == .confirm, panel == nil else { return }
    begin(live: false)
  }
  func useSample() {
    guard route == .call, panel == .pause || panel == .denied, !busy else { return }
    lesson.setSource(live: false)
    resume()
  }
  func selectCamera() {
    guard route == .call, panel == .pause, lesson.topic.startsInCall, !busy else { return }
    invalidate()
    #if DEBUG
      if DebugFixture.current == .denied {
        show(.denied)
        return
      }
      if DebugFixture.current == .cameraLost {
        lesson.setSource(live: true)
        resume()
        return
      }
    #endif
    busy = true
    let v = ticket
    Task {
      let ok = await AVCaptureDevice.requestAccess(for: .video)
      guard ticket == v else { return }
      busy = false
      guard panel == .pause else { return }
      guard ok else {
        show(.denied)
        return
      }
      for _ in 0..<15 where UIApplication.shared.applicationState == .inactive {
        try? await Task.sleep(for: .milliseconds(100))
      }
      guard ticket == v, panel == .pause, UIApplication.shared.applicationState == .active else {
        return
      }
      let position: AVCaptureDevice.Position = lesson.rear ? .back : .front
      if AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) == nil {
        show(.denied)
        warning = lesson.rear ? "此设备没有可用的后置镜头。" : "此设备没有可用的前置镜头。"
        return
      }
      lesson.setSource(live: true)
      resume()
    }
  }
  private func begin(live: Bool) {
    invalidate()
    preview.stop()
    panel = nil
    notice = ""
    lesson = Lesson(selectedTopic, live: live)
    busy = false
    swapped = false
    speaker = true
    clean = false
    motion = false
    lastAction = nil
    previous = nil
    accumulated = 0
    runningSince = nil
    route = .call
    if lesson.live && lesson.on { capture(rear: false, action: nil) } else { ready() }
  }
  func ready() {
    runningSince = ProcessInfo.processInfo.systemUptime
    guide()
  }
  func freeze() {
    if let now = runningSince { accumulated += ProcessInfo.processInfo.systemUptime - now }
    runningSince = nil
    busy = false
    preview.stop()
    motion = false
    invalidate()
  }
  func pause() {
    guard route == .call else { return }
    freeze()
    panel = .pause
  }
  func background() {
    if route == .call {
      pause()
    } else {
      busy = false
      invalidate()
      panel = nil
    }
  }
  func resume() {
    guard route == .call else { return }
    panel = nil
    if lesson.live && lesson.on {
      capture(rear: lesson.rear, action: nil)
    } else {
      ready()
    }
  }
  func finish() {
    guard route == .call else { return }
    freeze()
    panel = nil
    route = .videoLessons
  }
  func showResult() {
    guard route == .callEnded || (route == .call && lesson.completed) else { return }
    if route == .call { freeze() }
    route = .result
    if lesson.completed { guide() }
  }
  func capture(rear: Bool, action: Control?, rollback: Bool = false) {
    busy = true
    let id = lesson.id
    preview.start(
      rear: rear,
      ready: { [weak self] in
        guard let self, self.lesson.id == id, self.route == .call else { return }
        self.busy = false
        if let action {
          self.commit(action)
        } else if rollback {
          self.notify("切换失败，已恢复原来的画面。")
          self.guide()
        } else {
          self.ready()
        }
      },
      failed: { [weak self] in
        guard let self, self.lesson.id == id, self.route == .call else { return }
        if action == .flip && self.busy && !rollback {
          self.capture(rear: self.lesson.rear, action: nil, rollback: true)
        } else {
          self.freeze()
          self.panel = .fault
        }
      })
  }
  func operate(_ c: Control) {
    // Hanging up must remain available even during a camera change.
    if c == .hang {
      guard route == .call, panel == nil else { return }
      commit(c)
      return
    }
    guard active, panel == nil, !busy || (lesson.on && c == .camera), lesson.on || c != .flip else {
      return
    }
    if previous == c && previousTime.duration(to: .now) < .milliseconds(380) { return }
    previous = c
    previousTime = .now
    invalidate()
    if c != .mic {
      motion = false
      preview.stopMotion()
    }
    if lesson.live {
      if c == .flip {
        capture(rear: !lesson.rear, action: c)
        return
      }
      if c == .camera {
        if !lesson.on {
          capture(rear: lesson.rear, action: c)
          return
        }
        preview.stop()
        busy = false
      }
    }
    commit(c)
  }
  private func commit(_ c: Control) {
    lesson.apply(c)
    switch c {
    case .hang:
      freeze()
      notice = ""
      route = .callEnded
      return
    case .mic: lastAction = lesson.muted ? "关闭麦克风" : "打开麦克风"
    case .camera: lastAction = lesson.on ? "打开摄像头" : "关闭摄像头"
    case .flip: lastAction = "切换镜头"
    }
    if lesson.completed {
      showResult()
      return
    }
    guide()
  }
  func toggleMotion() {
    guard active, !busy, mayMeasure, preview.motionAvailable else { return }
    motion.toggle()
    if motion { preview.observeMotion() } else { preview.stopMotion() }
    lastAction = motion ? "开启转动检测" : "停止转动检测"
    guide()
  }

  func auxiliary(_ path: String) {
    guard active, !busy else { return }
    switch path {
    case "swap": swapped.toggle(); lastAction = "交换大小窗"
    case "speaker": speaker.toggle(); lastAction = "切换扬声器"
    default: clean.toggle(); lastAction = "切换背景效果"
    }
    guide()
  }

  private func guide() {
    invalidate()
    if active { highlight = lesson.target }
    // Only a new practice requests an opening, even if we return to the first screen.
    if needsIntroduction {
      needsIntroduction = false
      reportedConnectionIssue = false
      request(.introduction)
      return
    }
    guard route == .payment || route == .packet || selectedTopic != .free else { return }
    request(.guide)
  }

  func redirect(from control: String) {
    guard panel == nil, route == .payment || route == .packet
      || (route == .weChat && selectedTopic != .free) else { return }
    invalidate()
    request(.redirect(control))
  }

  func tapOrb() {
    guard tutorActive, !busy, panel == nil else { return }
    switch voice.phase {
    case .idle, .speaking, .introducing, .guiding, .feedback: listen()
    case .preparing, .listening, .recorded, .encoding, .waiting: invalidate()
    }
  }
  private func feedback(_ issue: VoiceIssue) {
    guard tutorActive, panel == nil else { return }
    if active { highlight = lesson.target }
    if issue != .offline, QwenTutor.configured, !UIAccessibility.isVoiceOverRunning {
      request(.feedback(issue))
    } else {
      showLocalFeedback(issue)
    }
  }

  private func showLocalFeedback(_ issue: VoiceIssue) {
    switch issue {
    case .guidanceUnavailable, .offline, .timeout, .unavailable: reportedConnectionIssue = true
    case .unheard, .microphone, .invalidQuestion: break
    }
    lastReply = issue.status
    voice.display(issue.status, phase: .feedback)
    UIAccessibility.post(notification: .announcement, argument: issue.status)
    voice.finishReply()
  }

  private func listen() {
    invalidate()
    guard QwenTutor.configured else {
      feedback(.unavailable)
      return
    }
    voice.listen()
  }

  private func submit(recording clip: Data) {
    guard tutorActive, panel == nil else { return }
    invalidate()
    request(.voice(clip))
  }

  private var context: TutorContext {
    if route == .packet { return TutorContext(packet: packet) }
    if route == .payment { return TutorContext(payment: payment) }
    if route == .weChat {
      return TutorContext(topic: selectedTopic, step: dialStep)
    }
    return TutorContext(lesson: lesson, swapped: swapped, speaker: speaker, effect: clean,
                        lastAction: lastAction,
                        motionDetection: mayMeasure && preview.motionAvailable ? motion : nil)
  }

  private func request(_ input: TutorInput) {
    let current = ticket
    let snapshot = context
    let screen = route
    let overlay = panel
    switch input.mode {
    case .introduction: voice.phase = .introducing
    case .guidance, .feedback: voice.phase = .guiding
    case .answer: voice.phase = .waiting
    }
    work = Task { [weak self] in
      do {
        // Skip intermediate screens when the user is already moving to the next step.
        if input.automatic { try await Task.sleep(for: .milliseconds(250)) }
        try Task.checkCancellation()
        try await QwenTutor.respond(to: input, in: snapshot) { [weak self] update in
          guard let self, self.ticket == current, self.route == screen, self.panel == overlay,
            !Task.isCancelled else { return }
          switch update {
          case .transcript(let text):
            if self.active { self.lesson.notePreference(text) }
          case .caption(let text):
            self.lastReply = text
            self.voice.display(text)
          case .audio(let pcm):
            self.voice.enqueue(pcm)
          }
        }
        guard let self, self.ticket == current, !Task.isCancelled else { return }
        self.work = nil
        self.reportedConnectionIssue = false
        self.voice.finishReply()
      } catch {
        guard let self, self.ticket == current, !Task.isCancelled,
          self.route == screen, self.panel == overlay else { return }
        self.work = nil
        self.voice.stop()
        // Never retry a failed feedback turn or resend the user's recording.
        if case .feedback(let issue) = input {
          self.showLocalFeedback(issue)
          return
        }
        if input.automatic {
          // Report an outage once per practice, while still trying guidance on later steps.
          self.lastReply = ""
          if self.tutorActive && !self.reportedConnectionIssue {
            self.showLocalFeedback(.guidanceUnavailable)
          }
          return
        }
        switch error {
        case QwenTurn.Invalid.unheard: self.feedback(.unheard)
        case QwenTurn.Invalid.question: self.feedback(.invalidQuestion)
        case QwenTutor.Failure.timeout, URLError.timedOut: self.feedback(.timeout)
        case URLError.notConnectedToInternet, URLError.networkConnectionLost: self.feedback(.offline)
        default: self.feedback(.unavailable)
        }
      }
    }
  }
}
