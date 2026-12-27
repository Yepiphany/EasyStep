import SwiftUI

struct PacketPractice: View {
  @Environment(Practice.self) private var app
  @Environment(\.scenePhase) private var scene
  @Environment(\.accessibilityReduceMotion) private var reduced
  private var step: PacketLesson.Step { app.packet.step }

  var body: some View {
    ZStack {
      if step == .complete {
        ResultPage()
      } else if app.packet.chatStep != nil {
        WeChatPractice()
      } else {
        PacketForm()
          .transition(.move(edge: .bottom))
          .zIndex(1)
      }
    }
    .animation(reduced ? nil : .easeInOut(duration: 0.27), value: app.packet.chatStep != nil)
    .task(id: scene == .active ? step : nil) {
      guard scene == .active else { return }
      switch step {
      case .processing: await advance(.delivered, after: 1.7)
      case .sentWithTools: await advance(.hideTools, after: 1.35)
      case .sent: await advance(.settle, after: 2.0)
      default: break
      }
    }
  }

  private func advance(_ event: PacketLesson.Event, after seconds: Double) async {
    try? await Task.sleep(for: .seconds(seconds))
    if !Task.isCancelled { app.packetStep(event) }
  }
}

private struct PacketForm: View {
  @Environment(Practice.self) private var app
  @Environment(\.accessibilityReduceMotion) private var reduced
  @FocusState private var writing: Bool
  @State private var pickingCover = false
  private let red = Color(rgb: 0xFA5941)
  private var packet: PacketLesson { app.packet }
  private var numeric: Bool { packet.step == .amount }
  private var processing: Bool { packet.step == .processing }
  private var confirming: Bool { packet.step == .confirm || processing }
  private var ready: Bool { packet.canPack }

  var body: some View {
    GeometryReader { g in
      let height = g.size.height
      let available = height - (numeric ? 232 : 0)
      ZStack(alignment: .bottom) {
        VStack(spacing: 0) {
          header
          if packet.exceedsLimit {
            Text(PacketLesson.limitMessage)
              .font(.system(size: app.large ? 18 : 15))
              .foregroundStyle(red)
              .frame(maxWidth: .infinity, minHeight: 35)
              .background(Color(rgb: 0xEDCF9A))
              .accessibilityIdentifier("packetLimit")
          }
          fields(height: available - (packet.exceedsLimit ? 35 : 0))
          if numeric {
            AmountKeyboard(
              title: "确定", color: red, enabled: packet.input.isPositive,
              highlighted: packet.shouldGuideToConfirm, onKey: app.packetKey, submit: dismissInput
            ).transition(.move(edge: .bottom))
          }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.payCanvas.ignoresSafeArea())
        .allowsHitTesting(!confirming).accessibilityHidden(confirming)

        if confirming {
          PracticeCheckout(
            title: "微信红包", amount: packet.input.formatted, processing: processing,
            close: { app.packetStep(.back) }, submit: { app.packetStep(.pay) }
          )
          .overlay(alignment: .top) {
            if processing { PacketConfirmationMark().padding(.top, 14) }
          }
        }
        if !processing {
          let bottom = confirming ? PracticeCheckout.height(in: g.size) : numeric ? 232.0 : 0
          let top = confirming ? 68 : min(480, max(60, available - 186))
          Color.clear.anchorPreference(key: TutorArea.self, value: .bounds) { $0 }
            .padding(.top, top).padding(.bottom, bottom).allowsHitTesting(false)
        }
      }
      .animation(reduced ? nil : .easeInOut(duration: 0.23), value: numeric)
      .animation(reduced ? nil : .easeInOut(duration: 0.24), value: confirming)
    }
    .font(.system(size: app.large ? 21 : 17)).foregroundStyle(Color(white: 0.1))
    .accessibilityAction(.escape) { back() }
    .onChange(of: writing) { _, focused in
      if focused {
        app.packetStep(.editGreeting)
      } else if packet.step == .greeting {
        app.packetStep(.endInput)
      }
    }
    .confirmationDialog("红包封面", isPresented: $pickingCover, titleVisibility: .visible) {
      ForEach(PacketLesson.Cover.allCases, id: \.self) { cover in
        Button(cover.rawValue) { app.selectCover(cover) }
      }
      Button("取消", role: .cancel) {}
    }
  }

  private func back() {
    writing = false
    app.packetStep(.back)
  }

  private func dismissInput() {
    if numeric { app.packetStep(.endInput) }
    writing = false
  }

  private var header: some View {
    ZStack {
      Text("发红包").fontWeight(.medium).accessibilityAddTraits(.isHeader)
      HStack {
        Button(action: back) {
          Image(systemName: "chevron.left").font(.system(size: 19))
            .frame(width: 48, height: 46).contentShape(Rectangle())
        }.accessibilityLabel("返回聊天").accessibilityIdentifier("packetBack")
        Spacer()
        Button {
          app.redirect(from: "更多选项")
        } label: {
          Image(systemName: "ellipsis").frame(width: 48, height: 46).contentShape(Rectangle())
        }.accessibilityLabel("更多选项")
      }
    }
  }

  private func fields(height: CGFloat) -> some View {
    let compact = height < 500
    return ScrollViewReader { scroller in
      ScrollView {
        VStack(spacing: 12) {
          amountField.id("amount")
          greetingField.id("greeting")
          coverField
          HStack(alignment: .center, spacing: 7) {
            Text("¥").font(.system(size: 33, weight: .medium))
            Text(packet.input.formatted).font(.system(size: 49, weight: .medium))
              .lineLimit(1).minimumScaleFactor(0.58).accessibilityIdentifier("packetTotal")
          }.padding(.top, compact ? 16 : 60)
          Button {
            guard ready else {
              dismissInput()
              return
            }
            writing = false
            app.packetStep(.pack)
          } label: {
            Text("塞钱进红包").fontWeight(.semibold).foregroundStyle(.white)
              .frame(width: 184, height: 49).background(red, in: .rect(cornerRadius: 6))
              .overlay {
                if ready && packet.step == .form { DialHighlight(radius: 9).padding(-3) }
              }
          }
          .buttonStyle(PacketButtonStyle(overLimit: packet.exceedsLimit))
          .disabled(!packet.input.isPositive).accessibilityIdentifier("packMoney")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: max(0, height - 46), alignment: .top)
        .background {
          Color.clear.contentShape(Rectangle()).onTapGesture(perform: dismissInput)
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      .onChange(of: writing) { _, focused in
        scroller.scrollTo(focused ? "greeting" : "amount", anchor: .top)
      }
    }
  }

  private var amountField: some View {
    Button {
      writing = false
      app.packetStep(.editAmount)
    } label: {
      HStack(spacing: 2) {
        Text("金额").foregroundStyle(packet.exceedsLimit ? red : Color(white: 0.1))
        Spacer()
        Text("¥" + (packet.input.amount.isEmpty ? "0.00" : packet.input.amount))
          .foregroundStyle(packet.exceedsLimit ? red : Color(white: packet.input.amount.isEmpty ? 0.68 : 0.1))
        if numeric { Color.wePay.frame(width: 1.5, height: 24) }
      }
      .padding(.horizontal, 16).frame(height: 56)
      .background(.white, in: .rect(cornerRadius: 5))
      .overlay {
        if !packet.input.isPositive && packet.step == .form { DialHighlight(radius: 7).padding(-2) }
      }
    }
    .accessibilityLabel("金额").accessibilityValue(packet.input.formatted)
    .accessibilityIdentifier("packetAmount")
  }

  private var greetingField: some View {
    HStack(spacing: 8) {
      TextField(
        PacketLesson.greetingPlaceholder,
        text: Binding(get: { packet.greeting }, set: { app.setGreeting($0) })
      )
      .focused($writing).submitLabel(.done).onSubmit { writing = false }
      .tint(Color.wePay).accessibilityLabel("祝福语").accessibilityIdentifier("packetGreeting")
      Image(systemName: "face.smiling").font(.system(size: 21)).foregroundStyle(Color.gray)
        .accessibilityHidden(true)
    }
    .padding(.horizontal, 16).frame(height: 63).background(.white, in: .rect(cornerRadius: 5))
    .contentShape(Rectangle()).onTapGesture { writing = true }
  }

  private var coverField: some View {
    Button {
      dismissInput()
      pickingCover = true
    } label: {
      HStack(spacing: 9) {
        Text("红包封面")
        Spacer()
        if packet.cover != .classic {
          PacketIcon(cover: packet.cover).frame(width: 27, height: 32)
          Text(packet.cover.rawValue)
        }
        Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(.gray)
      }.padding(.horizontal, 16).frame(height: 63).background(.white, in: .rect(cornerRadius: 5))
    }.accessibilityLabel("红包封面").accessibilityValue(packet.cover.rawValue)
      .accessibilityIdentifier("packetCover")
  }
}

private struct PacketButtonStyle: ButtonStyle {
  let overLimit: Bool
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(overLimit ? 1 : enabled ? (configuration.isPressed ? 0.7 : 1) : 0.5)
  }
}

/// Visual feedback only. No authentication or device biometrics are used.
private struct PacketConfirmationMark: View {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var checked = false
  var body: some View {
    ZStack {
      if checked {
        Image(systemName: "checkmark.circle").font(.system(size: 43, weight: .medium))
          .foregroundStyle(Color.mint)
          .transition(.scale.combined(with: .opacity))
      } else {
        ProgressView().controlSize(.large).tint(.mint)
      }
    }
    .frame(width: 94, height: 82).background(.black.opacity(0.89), in: .rect(cornerRadius: 24))
    .accessibilityHidden(true)
    .task {
      try? await Task.sleep(for: .milliseconds(780))
      if !Task.isCancelled {
        withAnimation(reduced ? nil : .easeOut(duration: 0.18)) { checked = true }
      }
    }
  }
}

struct SentPacketCard: View {
  let packet: PacketLesson
  @Environment(Practice.self) private var app

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 12) {
        PacketIcon(cover: packet.cover).frame(width: 37, height: 44)
        Text(verbatim: packet.message).lineLimit(2)
      }
      Text("红包").font(.system(size: app.large ? 16 : 12)).foregroundStyle(.white.opacity(0.88))
    }
    .padding(.horizontal, 12).padding(.vertical, 10)
    .frame(maxWidth: 248, minHeight: 85, alignment: .leading)
    .foregroundStyle(.white)
    .background(Color(rgb: 0xFA9D3B), in: .rect(cornerRadius: 5))
    .background(alignment: .topTrailing) {
      RoundedRectangle(cornerRadius: 1).fill(Color(rgb: 0xFA9D3B)).frame(width: 10, height: 10)
        .rotationEffect(.degrees(45)).offset(x: 5, y: 15)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("我，红包，" + packet.message)
    .accessibilityIdentifier("sentPacket")
  }
}

private struct PacketIcon: View {
  let cover: PacketLesson.Cover
  var body: some View {
    GeometryReader { g in
      ZStack {
        RoundedRectangle(cornerRadius: 3).fill(Color(rgb: cover == .bloom ? 0xD52A54 : 0xD93D24))
        Path { path in
          path.move(to: .zero)
          path.addLine(to: .init(x: g.size.width, y: 0))
          path.addLine(to: .init(x: g.size.width, y: g.size.height * 0.31))
          path.addQuadCurve(
            to: .init(x: 0, y: g.size.height * 0.31),
            control: .init(x: g.size.width / 2, y: g.size.height * 0.6))
          path.closeSubpath()
        }.fill(Color(rgb: cover == .bloom ? 0xFF7294 : 0xF95739))
        Image(
          systemName: cover == .classic
            ? "yensign.circle.fill" : cover == .spring ? "sun.max.fill" : "camera.macro"
        )
        .font(.system(size: g.size.width * 0.42)).foregroundStyle(Color(rgb: 0xFFDC85))
        .offset(y: -g.size.height * 0.07)
      }.clipShape(.rect(cornerRadius: 3))
    }.accessibilityHidden(true)
  }
}
