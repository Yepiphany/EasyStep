import AVFoundation
import SwiftUI

enum Route { case home, call, result, history }
enum Panel {
  case settings, challenge, source, denied, pause, exit, fault, help, fixed, ask, review, clear
  var coversCamera: Bool { self == .pause || self == .exit || self == .fault }
}

@MainActor @Observable final class Practice {
  var route = Route.home
  var panel: Panel?
  var lesson = Lesson()
  var draft = Lesson()
  var large: Bool { didSet { defaults.set(large, forKey: "large") } }
  var menuFirst: Bool { didSet { defaults.set(menuFirst, forKey: "menuFirst") } }
  #if DEBUG
    var testIntent = ""
  #endif
  let defaults: UserDefaults
  let voice = Voice()
  let history = LessonStore()
  let preview = Preview()
  var busy = false
  var started = false
  var swapped = false
  var speaker = true
  var clean = false
  var speechAllowed = false
  var motion = false
  var offline = false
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
    menuFirst = prefs.bool(forKey: "menuFirst")
    voice.onPlay = { [weak self] in self?.credit($0.level) }
    voice.onQuestion = { [weak self] in self?.heard($0) }
    voice.onIncomplete = { [weak self] text in
      guard let self, self.active, self.panel == nil else { return }
      self.show(.ask)
      self.input = text
      self.warning = text.isEmpty ? "没听清，请再说一次或打字。" : "只听清了一部分，请修改或重新说。"
    }
    voice.onUnavailable = { [weak self] in
      self?.show(.help)
      self?.warning = "本机语音识别不可用，请点选或打字。"
    }
    voice.onAudioError = { [weak self] in self?.notify("暂时不能播放语音，请使用点选帮助。") }
  }
  var active: Bool { route == .call && started && panel?.coversCamera != true }
  var mayMeasure: Bool { lesson.live && lesson.on && lesson.rear && !lesson.challenge }
  func notify(_ text: String) {
    noticeTask?.cancel()
    notice = text
    noticeTask = Task {
      try? await Task.sleep(for: .seconds(2.5))
      if !Task.isCancelled { notice = "" }
    }
  }
  func credit(_ level: Int) {
    guard active, level > lesson.highest else { return }
    lesson.delivered(level)
    save()
  }
  func save() { if started { history.write(lesson) } }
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
    offline = false
  }
  func show(_ p: Panel?) {
    if p == .help {
      guard active, !busy else { return }
      invalidate(clear: false)
    }
    voice.stop()
    warning = ""
    panel = p
    if p != .ask && p != .review { input = "" }
    if p != .fixed { offline = false }
  }
  func dismiss() {
    switch panel {
    case .pause, .exit, .fault: resume()
    case .source where draft.challenge: show(.challenge)
    case .denied: show(.source)
    case .review: show(.ask)
    case .fixed, .ask: show(.help)
    default: show(nil)
    }
  }
  func navigate(_ to: Route) {
    invalidate()
    notice = ""
    panel = nil
    route = to
  }
  func choose(_ topic: Topic, challenge: Bool = false) {
    draft = Lesson(topic, challenge: challenge)
    if topic == .free {
      begin(live: false)
    } else {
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
    lesson = Lesson(draft.topic, challenge: draft.challenge, live: live)
    started = false
    busy = false
    swapped = false
    speaker = true
    clean = false
    speechAllowed = false
    motion = false
    previous = nil
    orbPosition = nil
    accumulated = 0
    runningSince = nil
    route = .call
    if lesson.live && lesson.on { capture(rear: false, action: nil) } else { ready() }
  }
  func ready() {
    if !started {
      lesson.start = Date()
      lesson.date = lesson.start
      started = true
      save()
    }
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
  func resume(openHelp: Bool = false) {
    guard route == .call else { return }
    panel = nil
    if lesson.live && lesson.on {
      capture(rear: lesson.rear, action: nil, openHelp: openHelp)
    } else {
      if openHelp { panel = .help }
      ready()
    }
  }
  func finish(_ outcome: Outcome, showResult: Bool = false) {
    guard route == .call else { return }
    freeze()
    if started {
      lesson.end = outcome
      lesson.date = Date()
      save()
    }
    started = false
    panel = nil
    route = showResult ? .result : .home
    if showResult && outcome == .done { voice.say(Hint(lesson.resultTitle)) }
  }
  func retry(sample: Bool = false) {
    let live = lesson.live && !sample
    draft = lesson
    finish(sample ? .limited : .restart)
    begin(live: live)
  }
  func capture(rear: Bool, action: Control?, rollback: Bool = false, openHelp: Bool = false) {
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
          if !self.lesson.challenge { self.playGuide() }
        } else {
          if openHelp { self.panel = .help }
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
    if lesson.end == .done {
      finish(.done, showResult: true)
      return
    }
    save()
    if !lesson.challenge { playGuide() }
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
    guard active, !busy else { return }
    switch voice.phase {
    case .preparing, .listening, .transcribing, .waiting: invalidate()
    default:
      if lesson.topic == .free && hint == nil { show(.help) } else { playGuide() }
    }
  }
  func longPress() {
    guard active, !busy, panel == nil else { return }
    if [.listening, .preparing, .transcribing, .waiting].contains(voice.phase) {
      invalidate()
      return
    }
    if menuFirst || (lesson.challenge && lesson.highest == 0 && !speechAllowed)
      || hint?.choices == true || mayMeasure || lesson.keepOff
    {
      show(.help)
    } else {
      listen()
    }
  }
  func listen() {
    invalidate(clear: false)
    panel = nil
    speechAllowed = true
    voice.listen()
  }
  func present(_ next: Hint) {
    invalidate()
    panel = nil
    hint = next
    if next.mark != nil { credit(next.level) }
    voice.say(next)
    if next.choices { panel = .help }
  }
  func answer(_ tag: Intent, explicit: Bool = false) {
    if explicit && [.restore, .show_item, .show_self, .continue_task].contains(tag) {
      lesson.keepOff = false
    }
    let next = lesson.answer(tag)
    present(next)
  }
  func heard(_ text: String) {
    guard active, panel == nil else { return }
    let q = Question(text, lesson)
    if let tag = Question.localBoundary(text) {
      answer(tag)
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
    if text.contains("继续练习") || text.contains("继续原任务") {
      lesson.keepOff = false
      hint = nil
      playGuide()
      return
    }
    input = q.question
    review()
  }
  func review() {
    let q = Question(input, lesson)
    guard q.valid else {
      show(.ask)
      warning = "请输入 1–120 字，请勿包含号码、邮箱或密码。"
      return
    }
    input = q.question
    show(.review)
  }
  func submit() {
    let q = Question(input, lesson)
    guard active, q.valid, panel == .review else { return }
    if let local = Question.localBoundary(input) {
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
        active: !Task.isCancelled && self.active && self.panel == nil)
      {
      case .drop: return
      case .localMenu:
        self.show(.fixed)
        self.offline = true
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
