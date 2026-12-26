import Foundation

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

  var target: String {
    switch self {
    case .inbox: "搜索框下方的女儿联系人"
    case .chat: "底部聊天输入框右侧的加号"
    case .tools: "下方功能区第一排第三个视频通话"
    case .confirm: "底部菜单最上方的视频通话，语音通话上方"
    }
  }
}

enum VoiceIssue: String {
  case unheard = "未听清提问"
  case microphone = "麦克风不可用"
  case invalidQuestion = "问题太长或可能包含个人信息"
  case timeout = "等待回答超时"
  case offline = "网络中断"
  case unavailable = "暂时无法回答"

  var status: String {
    switch self {
    case .unheard: "没听清，请点我的头像再说一次。"
    case .microphone: "麦克风不可用，请检查手机的麦克风权限。"
    case .invalidQuestion: "请点我的头像，简短提问，别说个人信息。"
    case .timeout: "我没能及时回答，请点我的头像再试一次。"
    case .offline: "网络连接中断，请联网后点我的头像重试。"
    case .unavailable: "暂时无法回答，请稍后点我的头像再试。"
    }
  }
}

enum TutorInput {
  case introduction, guide, redirect(String), voice(Data), feedback(VoiceIssue)

  enum Mode: String {
    case introduction = "练习开场"
    case guidance = "操作引导"
    case answer = "回答用户的问题"
    case feedback = "语音提问失败反馈"

    var timeout: Int {
      switch self {
      case .introduction: 30
      case .guidance: 14
      case .answer: 22
      case .feedback: 8
      }
    }
  }

  var mode: Mode {
    switch self {
    case .introduction: .introduction
    case .guide, .redirect: .guidance
    case .voice: .answer
    case .feedback: .feedback
    }
  }

  var automatic: Bool { mode == .introduction || mode == .guidance }

  func instructions(prompt: String, context: TutorContext) throws -> String {
    let task = prompt + "\n本轮任务：\(mode.rawValue)。"
    // Feedback gets a new session with just the failure category.
    if case .feedback(let issue) = self {
      return task + "失败原因：\(issue.rawValue)。"
    }
    let state = String(decoding: try JSONEncoder().encode(context), as: UTF8.self)
    return task + "当前界面状态：\(state)"
  }

  static func valid(_ text: String) -> Bool {
    let s = text.precomposedStringWithCompatibilityMapping.replacingOccurrences(
      of: #"[\s().\-·]"#, with: "", options: .regularExpression)
    return !s.isEmpty && text.unicodeScalars.count <= 120
      && s.range(of: #"\d{4,}|@|验证码|密码|身份证"#, options: .regularExpression) == nil
  }
}

/// Only display state and task metadata cross the network. No frames or chat messages.
struct TutorContext: Encodable {
  let task: String
  let screen: String
  var target: String?
  var controls: [String]?
  var camera: String?
  var source: String?
  var microphone: String?
  var speaker: String?
  var localPane: String?
  var effect: Bool?
  var lastAction: String?
  var keepCameraOff: Bool?

  init(topic: Topic, step: DialStep) {
    task = topic.name
    screen = step.screen
    target = step.target
  }

  init(lesson: Lesson, swapped: Bool, speaker: Bool, effect: Bool, lastAction: String?,
       motionDetection: Bool? = nil) {
    task = lesson.topic.name
    if lesson.topic == .dial {
      screen = "已接通模拟视频通话，拨号练习已完成"
    } else if lesson.completed {
      screen = "练习完成"
      return
    } else {
      screen = "模拟视频通话中"
    }
    source = lesson.source
    camera = lesson.on ? lesson.direction : "已关，记忆" + (lesson.rear ? "后置" : "前置")
    microphone = lesson.muted ? "已关" : "已开"
    self.speaker = speaker ? "已开" : "已关"
    localPane = swapped ? "大窗" : "右上角小窗"
    self.effect = effect
    self.lastAction = lastAction
    keepCameraOff = lesson.keepOff
    let video = lesson.on ? "摄像头已开" : "摄像头已关"
    controls = [
      "左上角暂停", "右上角小窗交换画面", "第一排左侧麦克风", "第一排中间扬声器",
      "第一排右侧" + video, "左下角背景效果", "下方中间红色挂断",
      lesson.on ? "右下角双箭头切换镜头" : "右下角双箭头不可用",
    ]
    if lesson.topic == .dial { controls?.append("中下方完成练习") }
    if let motionDetection {
      controls?.append(motionDetection ? "右上角停止转动检测" : "右上角查看手机转动")
    }
    target = lesson.target?.rawValue
  }
}
