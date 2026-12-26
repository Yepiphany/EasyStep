import Foundation

/// Only the exercise state. No camera, accounts, payment credentials or payment provider.
struct PaymentLesson {
  static let recipient = "海阔天空（**山）"
  enum Kind: String {
    case scan = "扫码付款"
    case code = "使用付款码付款"
  }
  enum Step {
    case inbox, menu, scanning, amount, confirm, warning, code, processing, receipt, returned,
      complete
  }
  enum Event {
    case plus, scan, detected, pay, confirm, wallet, acknowledge, present, processed, finish,
      settle, back
  }

  let kind: Kind
  private(set) var step: Step = .inbox
  private(set) var amount = ""

  var canPay: Bool { amount.contains { "123456789".contains($0) } }
  var formattedAmount: String {
    let parts = amount.components(separatedBy: ".")
    let fraction = parts.count > 1 ? parts[1] : ""
    return (parts[0].isEmpty ? "0" : parts[0]) + "." + (fraction + "00").prefix(2)
  }

  mutating func enter(_ key: String) {
    guard step == .amount else { return }
    if key == "delete" {
      if !amount.isEmpty { amount.removeLast() }
    } else if key == "." {
      if !amount.contains(".") { amount = amount.isEmpty ? "0." : amount + "." }
    } else if key.count == 1 && "0123456789".contains(key) {
      if let dot = amount.firstIndex(of: ".") {
        guard amount[dot...].count < 3 else { return }
      } else {
        guard amount.count < 5 else { return }
        if amount == "0" { amount = "" }
      }
      amount += key
    }
  }

  @discardableResult
  mutating func apply(_ event: Event) -> Bool {
    switch (step, event) {
    case (.inbox, .plus): step = .menu
    case (.menu, .scan) where kind == .scan: step = .scanning
    case (.menu, .wallet) where kind == .code: step = .warning
    case (.warning, .acknowledge): step = .code
    case (.code, .present): step = .processing
    case (.scanning, .detected): step = .amount
    case (.amount, .pay) where canPay: step = .confirm
    case (.confirm, .confirm): step = .processing
    case (.processing, .processed): step = .receipt
    case (.receipt, .finish): step = .returned
    case (.returned, .settle): step = .complete
    case (.confirm, .back): step = .amount
    case (.menu, .back), (.scanning, .back), (.amount, .back), (.warning, .back), (.code, .back):
      amount = ""
      step = .inbox
    default: return false
    }
    return true
  }
}

extension TutorContext {
  init(payment: PaymentLesson) {
    task = payment.kind.rawValue
    switch payment.step {
    case .inbox:
      screen = "模拟微信列表"
      target = "右上角圆圈加号"
    case .menu:
      screen = "微信加号菜单"
      target = payment.kind == .scan ? "右上角菜单第三项扫一扫" : "右上角菜单最下方收付款"
    case .warning:
      screen = "收付款，付款码安全提醒"
      target = "阅读安全提醒，点中间绿色我知道了"
    case .code:
      screen = "收付款，已显示模拟条形码和付款码，优先使用零钱"
      target = "当面向商家出示付款码，本练习点底部模拟商家扫码"
    case .scanning:
      screen = "自动识别模拟收款码"
    case .amount:
      screen = "模拟付款给个人，收款人" + PaymentLesson.recipient
      target = payment.canPay ? "核对收款人和金额，点键盘右侧绿色付款" : "用下方数字键盘输入金额，例如0.01元"
      controls = ["数字键盘", "小数点", "右上角退格", "付款"]
    case .confirm:
      screen = "模拟付款确认，收款人" + PaymentLesson.recipient
      target = "再次核对收款人和金额，无误后点下方绿色支付，有误点左上角叉号"
    case .processing: screen = "正在模拟支付"
    case .receipt:
      screen = "模拟支付成功"
      target = "底部完成"
    case .returned: screen = "已回到模拟微信"
    case .complete: screen = "练习完成"
    }
  }
}
