import SwiftUI

struct AmountPage: View {
  @Environment(Practice.self) private var app
  private var payment: PaymentLesson { app.payment }
  private var confirming: Bool { payment.step == .confirm || payment.step == .processing }

  var body: some View {
    GeometryReader { g in
      ZStack(alignment: .bottom) {
        VStack(spacing: 0) {
          PaymentHeader(title: "付款")
          HStack {
            VStack(alignment: .leading, spacing: 4) {
              Text("付款给个人")
              Text(verbatim: PaymentLesson.recipient)
                .font(.system(size: app.large ? 19 : 15)).foregroundStyle(Color(white: 0.4))
            }
            Spacer()
            Image("Payee").resizable().frame(width: 46, height: 46)
              .clipShape(.rect(cornerRadius: 5)).accessibilityHidden(true)
          }.padding(.leading, 28).padding(.trailing, 20).frame(height: 90)
          VStack(alignment: .leading, spacing: 10) {
            Text("付款金额").font(.system(size: app.large ? 19 : 15))
            HStack(spacing: 2) {
              Text("¥").font(.system(size: 35, weight: .medium)).padding(.trailing, 7)
              Text(payment.amount).accessibilityIdentifier("amountValue").font(
                .system(size: 50, weight: .medium)
              )
              .lineLimit(1).minimumScaleFactor(0.5)
              if !confirming { Color.wePay.frame(width: 2, height: 53) }
            }.frame(height: 58)

            Divider()
            Button {
              app.redirect(from: "添加备注")
            } label: {
              Text("添加备注").font(.system(size: app.large ? 18 : 15))
                .foregroundStyle(Color(rgb: 0x576B95)).frame(minHeight: 44).contentShape(
                  Rectangle())
            }
            Spacer(minLength: 0)
          }.padding(.horizontal, 28).padding(.top, g.size.height > 650 ? 30 : 15)
            .background(
              Color.white, in: UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14))
          if !confirming {
            AmountKeyboard(
              title: "付款", color: .wePay, enabled: payment.canPay, highlighted: payment.shouldGuideToPay,
              onKey: app.amountKey, submit: { app.payStep(.pay) }
            )
            .transition(.move(edge: .bottom))
          }
        }
        .background(Color.payCanvas.ignoresSafeArea())
        .allowsHitTesting(!confirming).accessibilityHidden(confirming)
        if confirming {
          PracticeCheckout(
            title: "付款给" + PaymentLesson.recipient, amount: payment.formattedAmount,
            processing: payment.step == .processing, close: { app.payStep(.back) },
            submit: { app.payStep(.confirm) })
        }
      }
    }
  }
}

struct AmountKeyboard: View {
  let title: String
  let color: Color
  let enabled: Bool
  var highlighted = true
  let onKey: (String) -> Void
  let submit: () -> Void
  @Environment(Practice.self) private var app

  var body: some View {
    HStack(spacing: 8) {
      VStack(spacing: 8) {
        HStack(spacing: 8) {
          digit("1")
          digit("2")
          digit("3")
        }
        HStack(spacing: 8) {
          digit("4")
          digit("5")
          digit("6")
        }
        HStack(spacing: 8) {
          digit("7")
          digit("8")
          digit("9")
        }
        GeometryReader { g in
          HStack(spacing: 8) {
            digit("0")
            digit(".").frame(width: (g.size.width - 16) / 3)
          }
        }.frame(height: 48)
      }
      VStack(spacing: 8) {
        digit("delete")
        Button(action: submit) {
          Text(title).fontWeight(.medium).foregroundStyle(.white)
            .frame(maxWidth: .infinity).frame(height: 160)
            .background(color.opacity(enabled ? 1 : 0.4), in: .rect(cornerRadius: 5))
            .overlay { if enabled && highlighted { DialHighlight(radius: 6).padding(-2) } }
        }.disabled(!enabled).accessibilityIdentifier("pay")
      }.frame(width: app.large ? 89 : 84)
    }
    .buttonStyle(PaymentPress()).padding(8)
    .background(Color(white: 0.958), ignoresSafeAreaEdges: .bottom)
    .overlay(alignment: .top) { Divider() }
  }

  private func digit(_ key: String) -> some View {
    Button {
      onKey(key)
    } label: {
      Group {
        if key == "delete" {
          Image(systemName: "delete.left.fill").font(.system(size: 18))
        } else {
          Text(key).font(.system(size: app.large ? 26 : 22, weight: .medium))
        }
      }.frame(maxWidth: .infinity).frame(height: 48)
        .background(.white, in: .rect(cornerRadius: 5))
    }
    .accessibilityLabel(key == "delete" ? "退格" : key == "." ? "小数点" : key)
    .accessibilityIdentifier("key-" + key)
  }
}

struct PracticeCheckout: View {
  let title: String
  let amount: String
  let processing: Bool
  let close: () -> Void
  let submit: () -> Void

  static func height(in size: CGSize) -> CGFloat { min(442, size.height * 0.67) }

  var body: some View {
    GeometryReader { g in
      ZStack(alignment: .bottom) {
        Color.black.opacity(0.48).ignoresSafeArea().transition(.opacity)
          .onTapGesture { if !processing { close() } }.accessibilityHidden(true)
        confirmation.frame(height: Self.height(in: g.size))
          .background {
            UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14)
              .fill(Color.white).ignoresSafeArea(edges: .bottom)
          }
          .transition(.move(edge: .bottom))
      }
    }
  }

  private var confirmation: some View {
    VStack(spacing: 0) {
      HStack {
        if !processing {
          Button {
            close()
          } label: {
            Image(systemName: "xmark").frame(width: 48, height: 48).contentShape(Rectangle())
          }.accessibilityLabel("关闭").accessibilityIdentifier("closePayment")
        }
        Spacer()
        Text("模拟支付").fontWeight(.medium).foregroundStyle(Color.pine)
      }.padding(.trailing, 18).frame(height: 54)
      Text(verbatim: title)
      Text("¥ \(amount)").font(.system(size: 39, weight: .medium))
        .lineLimit(1).minimumScaleFactor(0.55).padding(.vertical, 8)
      Spacer()
      if !processing {
        WalletRow(preferred: false).padding(.horizontal, 22)
        Spacer()
        Button {
          submit()
        } label: {
          Text("支付").fontWeight(.medium).foregroundStyle(.white).frame(width: 182, height: 48)
            .background(Color.wePay, in: .rect(cornerRadius: 6))
            .overlay { DialHighlight(radius: 9).padding(-3) }
        }.accessibilityIdentifier("confirmPay")
      } else {
        ProgressView("模拟支付中").tint(.gray)
      }
      Spacer()
    }.frame(maxWidth: .infinity)
  }
}

struct WalletRow: View {
  let preferred: Bool
  @Environment(Practice.self) private var app
  var body: some View {
    VStack(spacing: 0) {
      Divider()
      HStack {
        Text(preferred ? "优先付款方式" : "付款方式")
        Spacer()
        Button {
          app.redirect(from: "更改付款方式")
        } label: {
          HStack(spacing: 5) {
            Text("更改")
            Image(systemName: "chevron.down").font(.system(size: 11))
          }.frame(minWidth: 48, minHeight: 44).contentShape(Rectangle())
        }
      }
      HStack {
        Image(systemName: "yensign.circle.fill").font(.system(size: 21)).foregroundStyle(
          Color.orange
        ).accessibilityHidden(true)
        Text("零钱")
        Spacer()
        Image(systemName: "checkmark").font(.system(size: 19, weight: .medium))
          .foregroundStyle(Color.wePay)
      }.padding(.horizontal, 16).frame(height: 54)
        .background(Color(rgb: 0xFFF9E5), in: .rect(cornerRadius: 4))
    }.font(.system(size: app.large ? 18 : 14)).foregroundStyle(Color(white: 0.46))
  }
}

private struct PaymentPress: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.55 : 1)
  }
}
