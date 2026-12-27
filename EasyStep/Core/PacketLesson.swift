import Foundation

struct PacketLesson {
  static let title = "学会发红包"
  static let greetingPlaceholder = "恭喜发财，大吉大利"
  static let maximumYuan = 200
  static let limitMessage = "单个红包金额不可超过\(maximumYuan)元"

  enum Step {
    case inbox, chat, tools, form, amount, greeting, confirm, processing, sentWithTools, sent,
      complete
  }

  enum Event {
    case selectDaughter, expand, collapse, open, editAmount, editGreeting, endInput, pack, pay
    case delivered, hideTools, settle, back
  }

  enum Cover: String, CaseIterable {
    case classic = "经典红"
    case spring = "新春"
    case bloom = "花开"
  }

  private(set) var step: Step = .inbox
  private(set) var input = PracticeAmount()
  private(set) var greeting = ""
  private(set) var cover = Cover.classic

  var message: String {
    let trimmed = greeting.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? Self.greetingPlaceholder : trimmed
  }

  var chatStep: DialStep? {
    switch step {
    case .inbox: .inbox
    case .chat, .sent: .chat
    case .tools, .sentWithTools: .tools
    default: nil
    }
  }
  var delivered: Bool { step == .sentWithTools || step == .sent }
  var editing: Bool { step == .form || step == .amount || step == .greeting }
  var exceedsLimit: Bool {
    let value = Decimal(string: input.formatted, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    return value > Decimal(Self.maximumYuan)
  }
  var canPack: Bool { input.isPositive && !exceedsLimit }
  // 1 and 10 are valid amounts and also the first digits of the 100 yuan example.
  var shouldGuideToConfirm: Bool { canPack && input.amount != "1" && input.amount != "10" }

  mutating func enter(_ key: String) {
    if step == .amount { input.enter(key) }
  }
  mutating func setGreeting(_ text: String) {
    if editing { greeting = text }
  }
  mutating func select(_ choice: Cover) {
    if editing { cover = choice }
  }

  @discardableResult
  mutating func apply(_ event: Event) -> Bool {
    switch (step, event) {
    case (.inbox, .selectDaughter): step = .chat
    case (.chat, .expand): step = .tools
    case (.tools, .collapse): step = .chat
    case (.tools, .open): step = .form
    case (.form, .editAmount), (.greeting, .editAmount): step = .amount
    case (.form, .editGreeting), (.amount, .editGreeting): step = .greeting
    case (.amount, .endInput), (.greeting, .endInput), (.confirm, .back): step = .form
    case (_, .pack) where editing && canPack: step = .confirm
    case (.confirm, .pay): step = .processing
    case (.processing, .delivered): step = .sentWithTools
    case (.sentWithTools, .hideTools): step = .sent
    case (.sent, .settle):
      self = PacketLesson()
      step = .complete
    case (.chat, .back), (.tools, .back): step = .inbox
    case (_, .back) where editing:
      self = PacketLesson()
      step = .tools
    default: return false
    }
    return true
  }
}

extension TutorContext {
  // The typed greeting and amount stay out of the tutor request.
  init(packet: PacketLesson) {
    task = PacketLesson.title
    if packet.exceedsLimit {
      screen = "发红包，" + PacketLesson.limitMessage
      target = packet.step == .amount ? "点数字键盘右上角的退格键修改金额" : "点上方金额一栏修改金额"
      return
    }
    switch packet.step {
    case .inbox:
      screen = "模拟微信首页"
      target = DialStep.inbox.target
    case .chat:
      screen = "女儿聊天"
      target = DialStep.chat.target
    case .tools:
      screen = "女儿聊天的更多功能"
      target = "下方第二排最左边的红包"
    case .form:
      screen = "给女儿发红包"
      target = packet.canPack ? "可改祝福语，核对好后点塞钱进红包" : "点上方金额一栏"
    case .amount:
      screen = "红包金额数字键盘"
      target = packet.shouldGuideToConfirm
        ? "点数字键盘右侧的确定"
        : "用数字键盘练习输入100元，先点一，再点两次零，填好后点确定"
    case .greeting:
      screen = "正在编辑红包祝福语"
      target = "写好祝福语后点键盘完成，也可以使用默认祝福语"
    case .confirm:
      screen = "微信红包模拟支付确认"
      target = "核对红包金额后点下方绿色支付，想修改点左上角叉号"
    case .processing: screen = "正在模拟发送红包"
    case .sentWithTools, .sent: screen = "模拟红包已显示在女儿聊天中"
    case .complete: screen = "练习完成"
    }
  }
}
