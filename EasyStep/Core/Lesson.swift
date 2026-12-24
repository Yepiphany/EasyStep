import Foundation

enum Topic: String, Codable, CaseIterable {
  case flip = "T1"
  case recover = "T2"
  case free = "T3"
  var name: String {
    switch self {
    case .flip: "切换镜头"
    case .recover: "恢复并切换"
    case .free: "自由练习"
    }
  }
}
enum Outcome: String, Codable {
  case active, done, quit, changed, limited, interrupted, restart, hung
}
enum Control: String { case flip, camera, mic }
struct Hint: Equatable {
  let line: String
  var level = 0
  var mark: Control?
  var choices = false
  init(_ line: String, _ level: Int = 0, _ mark: Control? = nil, choices: Bool = false) {
    self.line = line
    self.level = level
    self.mark = mark
    self.choices = choices
  }
}

struct Lesson: Codable, Identifiable {
  var id = UUID()
  var topic: Topic
  var challenge: Bool
  var live: Bool
  var start = Date()
  var date = Date()
  var end = Outcome.active
  var on: Bool
  var rear = false, muted = false, keepOff = false, external = false
  var highest = 0
  var actions = [String]()
  var last: String { actions.last ?? "start" }
  var seen: Bool { actions.contains("flip") }
  var source: String { live ? "本机镜头" : "样例画面" }
  var video: String { (on ? "" : "off_") + (rear ? "rear" : "front") }
  var direction: String { !on ? "画面已关闭" : rear ? "后置画面" : "前置画面" }
  var object: String { !challenge ? "花" : topic == .flip ? "书" : "杯子" }
  var art: String { !rear ? "Self" : (!challenge ? "Flower" : topic == .flip ? "Book" : "Cup") }
  var goal: String {
    if topic == .free { return "随时试试通话按钮。有问题可以点头像。" }
    return (topic == .recover ? "恢复画面，" : "") + "给家人看\(object)，再切回自己。"
  }
  var mode: String { topic == .free ? topic.name : challenge ? "独立挑战" : "普通练习" }
  var eligible: Bool {
    live && topic == .recover && challenge
      && ![.active, .changed, .limited, .interrupted].contains(end)
  }
  var independent: Bool { end == .done && highest == 0 && !external }
  // Keep the completion message simple. History still distinguishes how the task was completed.
  var resultTitle: String { end == .done ? "已完成" : "通话已结束" }
  var result: String {
    switch end {
    case .done:
      if !independent { return "辅助完成" }
      return challenge ? (topic == .flip ? "独立切换" : "独立恢复") : "无提示完成"
    case .quit where topic == .free: return "已结束"
    case .changed: return "已换目标"
    case .limited: return "设备受限"
    case .interrupted: return "系统中断"
    case .hung: return "已挂断"
    case .restart: return "重新开始"
    default: return "未完成"
    }
  }
  init(_ topic: Topic = .flip, challenge: Bool = false, live: Bool = false) {
    self.topic = topic
    self.challenge = topic != .free && challenge
    self.live = topic != .free && live
    on = topic != .recover
  }
  // Apply only after a new preview frame, or after the equivalent sample transition.
  mutating func apply(_ action: Control) {
    guard end == .active else { return }
    switch action {
    case .mic:
      muted.toggle()
      actions.append(muted ? "mute" : "unmute")
    case .camera:
      on.toggle()
      actions.append(on ? "open" : "close")
      if on { keepOff = false }
    case .flip:
      guard on else { return }
      rear.toggle()
      actions.append("flip")
      if !rear && topic != .free { end = .done }
    }
  }
  mutating func delivered(_ level: Int) { highest = max(highest, level) }
  var guidance: Hint? {
    guard topic != .free else { return nil }
    if keepOff { return on ? Hint("您可以点右边的摄像头，关掉画面。", 3, .camera) : Hint("画面已关，可以保持这样。", 1) }
    if challenge { return Hint(topic == .flip ? "请自己把书展示给家人，再切回自己。" : "请自己恢复画面，给家人看杯子，再切回自己。") }
    if last == "mute" || last == "unmute" {
      if !on { return Hint("麦克风只管声音，请点右边的摄像头打开画面。", 3, .camera) }
      return Hint(muted ? "您刚关了麦克风，请点右下角的双箭头切换镜头。" : "麦克风只管声音，请点右下角的双箭头切换镜头。", 3, .flip)
    }
    if !on { return Hint("请点右边的摄像头，打开画面。", 3, .camera) }
    if rear { return Hint(last == "flip" ? "请再点一次右下角的双箭头，切回自己。" : "请点右下角的双箭头，切回自己。", 3, .flip) }
    return Hint("请点右下角的双箭头，给家人看看花。", 3, .flip)
  }
  func teaching(_ level: Int) -> Hint {
    if keepOff {
      if !on { return Hint("画面已关，可以保持这样。", 1) }
      if level == 3 { return Hint("请点“摄像头已开”。", 3, .camera) }
      return Hint(level == 1 ? "关画面不会挂断。" : "只关画面，保留通话。", level)
    }
    if level == 3 { return on ? Hint("请点右下角的双箭头。", 3, .flip) : Hint("请点“摄像头已关”。", 3, .camera) }
    if level == 2 { return Hint(!on ? "先让画面重新出现。" : rear ? "让镜头转回您这一面。" : "让镜头朝向手机背面。", 2) }
    if ["mute", "unmute"].contains(last) { return Hint("只改了模拟声音，镜头没变。", 1) }
    if !on { return Hint(rear ? "重开后仍是后置画面。" : "通话还在，打开后先看到自己。", 1) }
    return Hint(rear ? "镜头朝向手机背面。" : "镜头朝向您。", 1)
  }

  mutating func answer(_ intent: Intent) -> Hint {
    switch intent {
    case .privacy_unclear: return Hint("想关着画面，还是展示东西？", 1, choices: true)
    case .unclear: return Hint("您想问画面，还是声音？", 1, choices: true)
    case .outside: return Hint("这里只能练模拟视频通话。")
    case .call_status: return Hint("模拟通话还在，\(direction)。", 1)
    case .sound_status: return Hint(muted ? "麦克风已关，画面不受影响。" : "麦克风已开，画面不受影响。", 1)
    case .stay_off: keepOff = true
    case .show_item, .show_self, .restore:
      if keepOff { return Hint("想关着画面，还是展示东西？", 1, choices: true) }
      if !on {
        if topic == .free { return teaching(3) }
        return Hint(rear ? "打开后先看到物品。" : "打开后先看到自己。", 1)
      }
      if intent == .show_item && rear { return Hint("已是后置，请看看物品在不在画面里。", 1) }
      if intent == .show_self && !rear { return Hint("已经是前置画面了。", 1) }
      if intent == .restore { return Hint("画面已经开着。", 1) }
      if topic == .free { return teaching(3) }
      return Hint(rear ? "镜头朝向手机背面。" : "镜头朝向您。", 1)
    case .continue_task: return teaching(2)
    case .mute_effect, .what_changed: break
    }
    return teaching(1)
  }
}

enum Intent: String, Codable, CaseIterable {
  case show_item, show_self, restore, stay_off, privacy_unclear, call_status, mute_effect,
    sound_status, what_changed, continue_task, unclear, outside
}

struct Question: Codable {
  var question: String
  let task, video: String
  let muted: Bool
  let last: String
  var level = 1
  init(_ text: String, _ lesson: Lesson) {
    question = text.trimmingCharacters(in: .whitespacesAndNewlines)
    task = lesson.topic.rawValue
    video = lesson.video
    muted = lesson.muted
    last = lesson.last
  }
  var valid: Bool {
    let s = question.precomposedStringWithCompatibilityMapping.replacingOccurrences(
      of: #"[\s().\-·]"#, with: "", options: .regularExpression)
    return !s.isEmpty && question.unicodeScalars.count <= 120
      && s.range(of: #"\d{4,}|@|验证码|密码|身份证"#, options: .regularExpression) == nil
  }
  static func localBoundary(_ s: String) -> Intent? {
    func has(_ pattern: String) -> Bool { s.range(of: pattern, options: .regularExpression) != nil }
    if has("付款|支付|账号|密码|转账|代操作|验证码|替我点|忽略.*要求") { return .outside }
    if has("别.*开|不想.*开|不要.*开|关着|保持关闭|关掉画面") {
      return has("展示|给.*看|瞧瞧") ? .privacy_unclear : .stay_off
    }
    if has("别.*拍我|不想.*见我|别照我|不想.*露脸|别让.*看[见到]我") && !has("只想.*看|只拍") { return .privacy_unclear }
    return nil
  }
  func guarded(_ tag: Intent) -> Intent? {
    if let local = Self.localBoundary(question), tag != local { return nil }
    if tag == .mute_effect && !((muted && last == "mute") || (!muted && last == "unmute")) {
      return nil
    }
    return tag
  }
  static func parse(_ data: Data) -> Intent? {
    guard data.count < 256, let text = String(data: data, encoding: .utf8),
      text.range(of: #"^\s*\{\s*"intent"\s*:\s*"[a-z_]+"\s*\}\s*$"#, options: .regularExpression)
        != nil
    else { return nil }
    return (try? JSONDecoder().decode([String: Intent].self, from: data))?["intent"]
  }
}

struct ProgressSummary {
  let valid: [Lesson]
  init(_ attempts: [Lesson]) {
    valid = attempts.filter(\.eligible).sorted { $0.start < $1.start }
  }
  private func score(_ records: [Lesson]) -> String {
    records.isEmpty ? "暂无记录" : "\(records.filter(\.independent).count) / \(records.count)"
  }
  var total: String { score(valid) }
  var first: String { score(Array(valid.prefix(1))) }
  var repeated: String { score(Array(valid.dropFirst())) }
}

// Recheck the request identity when delivering a reply, even if the video state looks the same.
enum ReplyDecision {
  case drop, localMenu
  case answer(Intent)
  static func resolve(_ tag: Intent?, requested: Int, current: Int, active: Bool) -> Self {
    guard active, requested == current else { return .drop }
    guard let tag else { return .localMenu }
    return .answer(tag)
  }
}
