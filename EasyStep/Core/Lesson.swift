import Foundation

enum Topic: String, Codable, CaseIterable {
  // Keep the original IDs stable for stored traces and accessibility clients.
  case dial = "T0"
  case flip = "T1"
  case recover = "T2"
  case free = "T3"
  var startsInCall: Bool { self == .flip || self == .recover }
  var name: String {
    switch self {
    case .dial: "进入视频通话"
    case .flip: "切换镜头"
    case .recover: "恢复并切换"
    case .free: "自由练习"
    }
  }
}
enum Control: String { case flip, camera, mic, hang }
struct Lesson {
  let id = UUID()
  let topic: Topic
  private(set) var live: Bool
  private(set) var completed = false
  var on: Bool
  var rear = false, muted = false, keepOff = false
  var source: String { live ? "本机镜头" : "样例画面" }
  var video: String { (on ? "" : "off_") + (rear ? "rear" : "front") }
  var direction: String { !on ? "画面已关闭" : rear ? "后置画面" : "前置画面" }
  var art: String { rear ? "Flower" : "Self" }
  var resultTitle: String { completed ? "已完成" : "通话已结束" }

  init(_ topic: Topic = .flip, live: Bool = false) {
    self.topic = topic
    self.live = topic.startsInCall && live
    on = topic != .recover
  }
  mutating func setSource(live: Bool) {
    self.live = topic.startsInCall && live
  }
  // Apply only after a new preview frame, or after the equivalent sample transition.
  mutating func apply(_ action: Control) {
    guard !completed else { return }
    switch action {
    case .hang:
      if topic == .dial { completed = true }
    case .mic:
      muted.toggle()
    case .camera:
      on.toggle()
      if on { keepOff = false }
    case .flip:
      guard on else { return }
      rear.toggle()
      if !rear && topic.startsInCall { completed = true }
    }
  }
  // This is also the visual highlight. Only a tap on the control can change the lesson.
  var target: Control? {
    guard !completed else { return nil }
    if topic == .dial { return .hang }
    guard topic.startsInCall else { return nil }
    if keepOff { return on ? .camera : nil }
    return on ? .flip : .camera
  }

  // Keep an explicit camera preference across turns without storing what the user said.
  mutating func notePreference(_ text: String) {
    if text.range(of: "别.*开|不想.*开|不要.*开|关着|保持关闭|关掉画面|别.*拍我|不想.*见我|不想.*露脸|别照我|别让.*看[见到]我",
                  options: .regularExpression) != nil {
      keepOff = true
    } else if ["继续练习", "继续原任务", "恢复画面", "打开摄像头", "打开画面"].contains(where: text.contains) {
      keepOff = false
    }
  }
}
