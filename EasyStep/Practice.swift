import AVFoundation
import SwiftUI

enum Route { case home, weChat, call, result }
enum DialStep {
  case inbox, chat, tools, confirm

  var screen: String {
    switch self {
    case .inbox: "微信列表"
    case .chat: "女儿聊天"
    case .tools: "更多功能"
    case .confirm: "选择通话方式"
    }
  }

  var instruction: String {
    switch self {
    case .inbox: "请点“女儿”，打开聊天。"
    case .chat: "请点聊天框右边的加号。"
    case .tools: "请点第一排的“视频通话”。"
    case .confirm: "再点一次“视频通话”，和女儿通话。"
    }
  }
}
enum Panel {
  case settings, source, denied, pause, exit, fault, ask, review
  var coversCamera: Bool { self == .pause || self == .exit || self == .fault }
}

@MainActor @Observable final class Practice {
  var route = Route.home
  var panel: Panel?
  var lesson = Lesson()
  private(set) var selectedTopic = Topic.flip
  private(set) var dialStep = DialStep.inbox
  private var useSample = false
  var large: Bool { didSet { defaults.set(large, forKey: "large") } }
  #if DEBUG
    var testIntent = ""
  #endif
  let defaults: UserDefaults
  let voice = Voice()
  let preview = Preview()
  var busy = false
  var swapped = false
  var speaker = true
  var clean = false
  var motion = false
  var hint: Hint?
  var input = ""
  var warning = ""
  var notice = ""
  var orbPosition: CGPoint?
  var accumulated: TimeInterval = 0
  var runningSince: TimeInterval?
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
    voice.onQuestion = { [weak self] in self?.heard($0) }
    voice.onIncomplete = { [weak self] text in
      guard let self, self.tutorActive, self.panel == nil else { return }
      self.show(.ask)
      self.input = text
      self.warning = text.isEmpty ? "没听清，请再说一次或打字。" : "只听清了一部分，请修改或重新说。"
    }
    voice.onUnavailable = { [weak self] in
      guard let self, self.tutorActive, self.panel == nil else { return }
      self.show(.ask)
      self.warning = "本机语音识别不可用，请输入文字。"
    }
    voice.onAudioError = { [weak self] in self?.notify("暂时不能播放语音，请稍后再试。") }
  }
  var active: Bool { route == .call && runningSince != nil }
  private var tutorActive: Bool { route == .weChat || active }
  var mayMeasure: Bool { lesson.live && lesson.on && lesson.rear }
  func notify(_ text: String) {
    noticeTask?.cancel()
    notice = text
    noticeTask = Task {
      try? await Task.sleep(for: .seconds(2.5))
      if !Task.isCancelled { notice = "" }
    }
  }
  func invalidate(clear: Bool = true) {
    ticket += 1
    work?.cancel()
    work = nil
    #if DEBUG
      testIntent = ""
    #endif
    voice.stop()
    if clear { hint = nil }
    input = ""
    warning = ""
  }
  func show(_ p: Panel?) {
    voice.stop()
    warning = ""
    panel = p
    if p != .ask && p != .review { input = "" }
  }
  func dismiss() {
    switch panel {
    case .pause, .exit, .fault: resume()
    case .source:
      show(nil)
      goTo(.tools)
    case .denied: show(.source)
    case .review: show(.ask)
    default: show(nil)
    }
  }
  func navigate(_ to: Route) {
    invalidate()
    notice = ""
    panel = nil
    route = to
  }
  func choose(_ topic: Topic, sample: Bool = false) {
    selectedTopic = topic
    useSample = sample || topic == .free
    orbPosition = nil
    navigate(.weChat)
    goTo(.inbox)
  }
  func goTo(_ step: DialStep) {
    guard route == .weChat, panel == nil else { return }
    notice = ""
    dialStep = step
    if selectedTopic == .free { invalidate() } else { present(Hint(step.instruction)) }
  }
  func confirmVideo() {
    guard route == .weChat, dialStep == .confirm, panel == nil else { return }
    if useSample {
      begin(live: false)
    } else {
      invalidate()
      dialStep = .tools
      show(.source)
    }
  }
  func selectCamera() {
    guard !busy else { return }
    #if DEBUG
      if DebugFixture.current == .denied {
        show(.denied)
        return
      }
      if DebugFixture.current == .cameraLost {
        begin(live: true)
        return
      }
    #endif
    busy = true
    let v = ticket
    Task {
      let ok = await AVCaptureDevice.requestAccess(for: .video)
      guard ticket == v else { return }
      busy = false
      guard panel == .source else { return }
      guard ok else {
        show(.denied)
        return
      }
      for _ in 0..<15 where UIApplication.shared.applicationState == .inactive {
        try? await Task.sleep(for: .milliseconds(100))
      }
      guard ticket == v, panel == .source, UIApplication.shared.applicationState == .active else {
        return
      }
      if AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) == nil {
        show(.denied)
        warning = "此设备没有可用的前置镜头。"
        return
      }
      begin(live: true)
    }
  }
  func begin(live: Bool) {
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
    previous = nil
    accumulated = 0
    runningSince = nil
    route = .call
    if lesson.live && lesson.on { capture(rear: false, action: nil) } else { ready() }
  }
  func ready() {
    runningSince = ProcessInfo.processInfo.systemUptime
    playGuide()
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
  func finish(showResult: Bool = false) {
    guard route == .call else { return }
    freeze()
    panel = nil
    route = showResult ? .result : .home
    if showResult && lesson.completed { voice.say(Hint(lesson.resultTitle)) }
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
          self.playGuide()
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
    if lesson.completed {
      finish(showResult: true)
      return
    }
    playGuide()
  }
  func auxiliary(_ path: String) {
    guard active, !busy else { return }
    if voice.phase == .waiting { invalidate(clear: false) }
    switch path {
    case "swap": swapped.toggle()
    case "speaker": speaker.toggle()
    default: clean.toggle()
    }
  }
  func playGuide() {
    guard active, !busy, panel == nil else { return }
    if let hint {
      voice.say(hint)
    } else if let guidance = lesson.guidance {
      present(guidance)
    }
  }
  func tapOrb() {
    guard tutorActive, !busy, panel == nil else { return }
    switch voice.phase {
    case .idle, .speaking: listen()
    case .preparing, .listening, .transcribing, .waiting: invalidate()
    }
  }
  func listen() {
    invalidate(clear: false)
    panel = nil
    voice.listen()
  }
  func present(_ next: Hint) {
    invalidate()
    panel = nil
    hint = next
    voice.say(next)
  }
  private func question(_ text: String) -> Question {
    if route == .weChat {
      return Question(text, beforeCall: selectedTopic, screen: dialStep.screen)
    }
    return Question(text, lesson)
  }
  func localIntent(_ text: String) -> Intent? {
    if let boundary = Question.localBoundary(text) { return boundary }
    guard route == .weChat else { return nil }
    if ["接通", "打出去", "打通"].contains(where: text.contains) { return .call_status }
    if ["再说", "重播", "点哪", "按哪", "哪个按钮", "下一步", "接下来", "继续", "怎么打", "加号", "视频通话"]
      .contains(where: text.contains) { return .continue_task }
    return nil
  }
  private func answer(_ tag: Intent) {
    guard route == .weChat else {
      present(lesson.answer(tag))
      return
    }
    switch tag {
    case .outside: present(Hint("我只能解答视频通话相关的问题。"))
    case .stay_off, .privacy_unclear: present(Hint("现在还没打开镜头，您可以先不拨打。"))
    case .call_status, .sound_status: present(Hint("还没接通。这里不会拨出真实电话。"))
    default: present(Hint(dialStep.instruction))
    }
  }
  func heard(_ text: String) {
    guard tutorActive, panel == nil else { return }
    if let tag = localIntent(text) {
      answer(tag)
      return
    }
    if route == .weChat {
      input = text
      review()
      return
    }
    if text.contains("再说") || text.contains("重播") {
      playGuide()
      return
    }
    if ["点哪里", "点哪儿", "按哪个", "哪个按钮"].contains(where: text.contains) {
      present(lesson.teaching(3))
      return
    }
    if text.contains("下一步") || text.contains("接下来") {
      present(lesson.teaching(2))
      return
    }
    if text.contains("继续通话") || text.contains("继续练习") || text.contains("继续原任务") {
      lesson.keepOff = false
      hint = nil
      playGuide()
      return
    }
    input = text
    review()
  }
  func review() {
    let q = question(input)
    guard q.valid else {
      show(.ask)
      warning = "请输入 1–120 字，请勿包含号码、邮箱或密码。"
      return
    }
    input = q.question
    show(.review)
  }
  func submit() {
    let q = question(input)
    guard tutorActive, q.valid, panel == .review else { return }
    if let local = localIntent(input) {
      answer(local)
      return
    }
    invalidate(clear: false)
    panel = nil
    let current = ticket
    voice.phase = .waiting
    work = Task { [weak self] in
      let response = await Classifier.classify(q)
      let tag = try? response.get()
      guard let self else { return }
      switch ReplyDecision.resolve(
        tag, requested: current, current: self.ticket,
        active: !Task.isCancelled && self.tutorActive && self.panel == nil)
      {
      case .drop: return
      case .unavailable:
        self.show(.ask)
        self.input = q.question
        self.warning = "暂时无法回答，请修改问题或稍后再试。"
        #if DEBUG
          if CommandLine.arguments.contains("-isolated"), case .failure(let reason) = response {
            self.testIntent = String(describing: reason)
          }
        #endif
      case .answer(let tag):
        self.answer(tag)
        #if DEBUG
          if CommandLine.arguments.contains("-isolated") { self.testIntent = tag.rawValue }
        #endif
      }
    }
  }
}
