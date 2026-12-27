import SwiftUI

extension Color {
  static let wePay = Color(rgb: 0x07BB5C)
  static let payCanvas = Color(rgb: 0xEDEDED)
}

struct PaymentPractice: View {
  @Environment(Practice.self) private var app
  @Environment(\.scenePhase) private var scene
  @Environment(\.accessibilityReduceMotion) private var reduced
  private var step: PaymentLesson.Step { app.payment.step }

  var body: some View {
    Group {
      if step == .complete {
        ResultPage()
      } else {
        content
          .font(.system(size: app.large ? 21 : 17))
          .foregroundStyle(Color(white: 0.1))
          .overlay { tutorSpace }
          .animation(reduced ? nil : .easeInOut(duration: 0.22), value: step)
      }
    }
    .task(id: scene == .active ? step : nil) {
      guard scene == .active else { return }
      switch step {
      case .scanning: await advance(.detected, after: 2.2)
      case .code: await advance(.present, after: 3.0)
      case .processing: await advance(.processed, after: 1.1)
      case .returned: await advance(.settle, after: 1.5)
      default: break
      }
    }
  }

  private func advance(_ event: PaymentLesson.Event, after seconds: Double) async {
    try? await Task.sleep(for: .seconds(seconds))
    if !Task.isCancelled { app.payStep(event) }
  }

  @ViewBuilder private var content: some View {
    switch step {
    case .inbox, .menu, .returned:
      WeChatPractice().allowsHitTesting(step != .returned)
    case .scanning:
      SimulatedScanner().accessibilityAction(.escape) { app.payStep(.back) }
    case .warning, .code, .amount, .confirm, .processing:
      Group {
        if app.payment.kind == .code { PaymentCodePage() } else { AmountPage() }
      }.accessibilityAction(.escape) { app.payStep(.back) }
    case .receipt:
      receipt
    case .complete: EmptyView()
    }
  }

  // The menu, numeric keyboard and confirmation controls stay outside the tutor's drag area.
  @ViewBuilder private var tutorSpace: some View {
    GeometryReader { g in
      let h = g.size.height
      switch step {
      case .inbox, .menu: tutorArea(top: 269, bottom: 60)
      case .warning: tutorArea(top: min(484, h - 198), bottom: 14)
      case .code: tutorArea(top: min(328, h - 280), bottom: 82)
      case .amount: tutorArea(top: min(305, h - 429), bottom: 240)
      case .confirm: tutorArea(top: max(0, min(143, h - 650)), bottom: PracticeCheckout.height(in: g.size))
      case .receipt: tutorArea(top: h * 0.45, bottom: 128)
      default: EmptyView()
      }
    }.allowsHitTesting(false)
  }

  private func tutorArea(top: CGFloat, bottom: CGFloat) -> some View {
    Color.clear.anchorPreference(key: TutorArea.self, value: .bounds) { $0 }
      .padding(.top, top).padding(.bottom, bottom)
  }

  private var receipt: some View {
    VStack(spacing: 0) {
      Label("模拟支付成功", systemImage: "checkmark.circle.fill")
        .font(.system(size: app.large ? 23 : 19, weight: .medium)).foregroundStyle(Color.wePay)
        .frame(height: 50)
      Spacer().frame(height: 74)
      if app.payment.kind == .scan {
        Image("Payee").resizable().frame(width: 48, height: 48).clipShape(.circle)
          .accessibilityHidden(true)
        Text(verbatim: PaymentLesson.recipient).padding(.top, 15)
        Text("¥ \(app.payment.formattedAmount)").font(.system(size: 46, weight: .medium))
          .lineLimit(1).minimumScaleFactor(0.55).padding(.top, 26)
      } else {
        Image(systemName: "storefront.fill").font(.system(size: 46))
          .foregroundStyle(Color.wePay).accessibilityHidden(true)
        Text("生活超市").font(.system(size: 27, weight: .medium))
          .accessibilityIdentifier("paymentStore")
        Text("¥ \(PaymentLesson.supermarketAmount)")
          .font(.system(size: 46, weight: .medium))
          .lineLimit(1).minimumScaleFactor(0.55).padding(.top, 26)
      }
      Spacer()
      Button {
        app.payStep(.finish)
      } label: {
        Text("完成").fontWeight(.medium).frame(width: 180, height: 50)
          .background(Color.payCanvas, in: .rect(cornerRadius: 6))
          .overlay { DialHighlight(radius: 8).padding(-3) }
      }.padding(.bottom, 86)
    }.frame(maxWidth: .infinity).background(Color.white.ignoresSafeArea())
  }
}

struct PaymentInboxRows: View {
  @Environment(Practice.self) private var app
  private let rows = [
    ("folder.fill", "文件传输助手", "[图片]", 0x17BE69),
    ("person.3.fill", "家人群", "周末一起吃饭吧", 0xED975C),
    ("leaf.fill", "社区活动", "明天上午去公园", 0x44A4A7),
    ("sun.max.fill", "老同学", "早上好！", 0xEABD4C),
    ("music.note", "合唱团", "[语音]", 0x8299D2),
    ("camera.fill", "摄影小组", "[图片]", 0x58B098),
  ]

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        ForEach(rows, id: \.1) { icon, name, message, color in
          Button {
            app.redirect(from: name)
          } label: {
            HStack(spacing: 12) {
              Image(systemName: icon).foregroundStyle(.white).frame(width: 46, height: 46)
                .background(Color(rgb: color), in: .rect(cornerRadius: 5))
              VStack(alignment: .leading, spacing: 4) {
                Text(name)
                Text(message).font(.system(size: app.large ? 17 : 14)).foregroundStyle(.gray)
              }
              Spacer()
            }.padding(.horizontal, 16).frame(height: app.large ? 82 : 74).contentShape(Rectangle())
          }.accessibilityLabel(name)
          Divider().padding(.leading, 74)
        }
      }
    }.scrollBounceBehavior(.basedOnSize)
  }
}

struct PaymentHeader: View {
  let title: String
  @Environment(Practice.self) private var app
  var body: some View {
    ZStack(alignment: .leading) {
      Text(title).fontWeight(.medium).frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
      Button {
        app.payStep(.back)
      } label: {
        Image(systemName: "chevron.left").font(.system(size: 19)).frame(width: 48, height: 46)
          .contentShape(Rectangle())
      }.accessibilityLabel("返回微信列表").accessibilityIdentifier("payBack")
    }
  }
}

/// Decorative modules only. No encoded data, payment token, or link.
struct PracticeCode: View {
  var body: some View {
    Canvas { context, size in
      let side = size.width / 21
      var path = Path()
      for y in 0..<21 {
        for x in 0..<21 {
          let dx = x >= 13 ? x - 14 : x
          let dy = y >= 13 ? y - 14 : y
          if dx < 8 && dy < 8 && (x < 8 || y < 8) {
            let distance = max(abs(dx - 3), abs(dy - 3))
            guard distance == 3 || distance <= 1 else { continue }
          } else if ((x * 37 + y * 13 + x * y * 11 + x * x + 5 * y * y) % 29) < 14 {
            continue
          }
          path.addRect(
            CGRect(x: CGFloat(x) * side, y: CGFloat(y) * side, width: side, height: side))
        }
      }
      context.fill(path, with: .color(.black), style: FillStyle(antialiased: false))
    }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
  }
}

private struct SimulatedScanner: View {
  @Environment(Practice.self) private var app
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var sweeping = false
  @State private var found = false
  var body: some View {
    GeometryReader { g in
      let edge = min(g.size.width * 0.43, g.size.height * 0.28)
      ZStack {
        Image("Checkout").resizable().scaledToFill()
          .frame(
            width: g.size.width,
            height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom
          )
          .position(
            x: g.size.width / 2,
            y: (g.size.height + g.safeAreaInsets.bottom - g.safeAreaInsets.top) / 2
          )
          .accessibilityHidden(true)
        VStack(spacing: 15) {
          Label("收款码", systemImage: "yensign.circle.fill").fontWeight(.semibold)
          ZStack {
            PracticeCode().frame(width: edge, height: edge).padding(16).background(.white)
            if found {
              Image(systemName: "checkmark.circle.fill").font(.system(size: 46))
                .foregroundStyle(.white, Color.wePay).symbolRenderingMode(.palette)
            }
          }
          Text(verbatim: PaymentLesson.recipient)
        }
        .padding(22).background(Color(rgb: 0xFFD762), in: .rect(cornerRadius: 16))
        .padding(7)
        .background(Color(rgb: 0xFFEFBA), in: .rect(cornerRadius: 20))
        .background {
          RoundedRectangle(cornerRadius: 20).fill(Color(rgb: 0xB6894D)).offset(y: 5)
        }
        .compositingGroup().shadow(color: .black.opacity(0.32), radius: 16, y: 16)
        .rotationEffect(.degrees(-6)).offset(y: -38)
        if !found {
          LinearGradient(
            colors: [.clear, Color.wePay.opacity(0.6)], startPoint: .top, endPoint: .bottom
          )
          .frame(height: 35).overlay(alignment: .bottom) { Color.mint.frame(height: 3) }
          .offset(y: (sweeping ? edge * 0.8 : -edge * 0.8) - 38)
        }
        VStack {
          HStack {
            Button {
              app.payStep(.back)
            } label: {
              Image(systemName: "chevron.left.circle.fill").font(.title2).frame(
                width: 48, height: 48)
            }.accessibilityLabel("取消扫码")
            Spacer()
          }
          Spacer()
          Text(found ? "扫描完成，正在打开" : "扫一扫").fontWeight(.medium)
            .padding(.horizontal, 25).padding(.vertical, 11)
            .background(.black.opacity(0.55), in: .capsule).padding(.bottom, 58)
        }.foregroundStyle(.white)
      }
    }
    .task {
      if !reduced { withAnimation(.linear(duration: 1.23)) { sweeping = true } }
      try? await Task.sleep(for: .seconds(1.25))
      if !Task.isCancelled { found = true }
    }
  }
}
