import SwiftUI

/// Local practice screens only. No contacts, chat history, or calls leave the app.
struct WeChatPractice: View {
  @Environment(Practice.self) private var app
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var showCallRecord = false
  var callDuration: String? = nil

  private var payment: Bool { app.route == .payment }
  private var packet: Bool { app.route == .packet }
  private var sentPacket: Bool { packet && app.packet.delivered }
  private var showingMenu: Bool { payment && app.payment.step == .menu }
  private var step: DialStep {
    if payment { return .inbox }
    if packet { return app.packet.chatStep ?? .tools }
    return callDuration == nil ? app.dialStep : .chat
  }
  private var expanded: Bool { step == .tools }
  private var confirming: Bool { step == .confirm }
  private let navigationHeight: CGFloat = 46
  private let canvas = Color(rgb: 0xEDEDED)
  private let toolbar = Color(rgb: 0xF7F7F7)
  private let dimming = Color.black.opacity(0.5)
  private let green = Color(rgb: 0x07C160)
  private var latest: String {
    if payment { return "周末一起散步吧" }
    if packet { return "今天真开心，谢谢您一直惦记我！" }
    return app.selectedTopic == .dial ? "有空吗？咱们打个视频吧" : "这会儿有空，咱们视频聊聊吧"
  }

  var body: some View {
    ZStack {
      VStack(spacing: 0) {
        navigation
        if step == .inbox { inbox } else { chat }
      }
      .background(canvas.ignoresSafeArea())
      .allowsHitTesting(!confirming && !showingMenu)
      .accessibilityHidden(confirming || showingMenu)
      ZStack {
        if confirming {
          dimming.ignoresSafeArea()
            .onTapGesture { app.goTo(.chat) }
            .accessibilityHidden(true)
            .transition(.opacity)
        }
      }
      .animation(reduced ? nil : .easeInOut(duration: 0.28), value: confirming)
      if payment {
        if showingMenu { paymentMenu.transition(.scale(scale: 0.86, anchor: .topTrailing).combined(with: .opacity)) }
      } else if !packet {
        callMenu
      }
    }
    .animation(reduced ? nil : .easeOut(duration: 0.15), value: showingMenu)
    .font(.system(size: app.large ? 21 : 17))
    .foregroundStyle(Color(rgb: 0x191919))
    .allowsHitTesting(callDuration == nil && !sentPacket)
    .accessibilityAction(.escape) { if callDuration == nil && !sentPacket { back() } }
  }

  private var chat: some View {
    VStack(spacing: 0) {
      conversation.anchorPreference(key: TutorArea.self, value: .bounds) {
        confirming || callDuration != nil || sentPacket ? nil : $0
      }
      VStack(spacing: 0) {
        composer.geometryGroup()
        if expanded {
          tools.geometryGroup()
            .transition(.asymmetric(
              insertion: .move(edge: .bottom).combined(with: .opacity), removal: .identity))
        }
      }
      .buttonStyle(ChatPressStyle.icon)
      .background(toolbar, ignoresSafeAreaEdges: .bottom)
    }
    .animation(reduced ? nil : .easeInOut(duration: 0.31), value: expanded)
  }

  // The menu covers the chat as the tools retract. Keep the tutor above the menu.
  private var callMenu: some View {
    GeometryReader { geometry in
      VStack(spacing: 0) {
        Color.clear
          .allowsHitTesting(false)
          .anchorPreference(key: TutorArea.self, value: .bounds) { confirming ? $0 : nil }
        if confirming {
          callOptions(bottomInset: geometry.safeAreaInsets.bottom)
            .transition(.move(edge: .bottom))
        }
      }
      .padding(.top, navigationHeight)
      .ignoresSafeArea(edges: .bottom)
      .animation(
        reduced ? nil : confirming ? .easeInOut(duration: 0.29) : .easeIn(duration: 0.15),
        value: confirming)
    }
  }

  private func back() {
    if payment { app.payStep(.back); return }
    if packet && step == .inbox { app.packetStep(.back); return }
    switch step {
    case .inbox: app.navigate(.videoLessons)
    case .confirm: app.goTo(.chat)
    case .chat, .tools: app.goTo(.inbox)
    }
  }

  private var navigation: some View {
    ZStack {
      Text(step == .inbox ? "微信" : "女儿")
        .font(.system(size: app.large ? 22 : 17, weight: .medium))
        .accessibilityAddTraits(.isHeader)
      HStack {
        Button(action: back) {
          Image(systemName: "chevron.left").font(.system(size: 19, weight: .regular))
            .frame(width: 48, height: navigationHeight).contentShape(Rectangle())
        }
        .accessibilityLabel(step == .inbox ? (packet ? "返回首页" : "返回练习列表") : "返回微信列表")
        .accessibilityIdentifier("chatBack")
        Spacer()
        Button {
          if payment { app.payStep(.plus) }
          else { app.redirect(from: step == .inbox ? "微信加号" : "聊天信息") }
        } label: {
          Image(systemName: step == .inbox ? "plus.circle" : "ellipsis")
            .font(.system(size: step == .inbox ? 20 : 19, weight: .regular))
            .frame(width: 48, height: navigationHeight).contentShape(Rectangle())
        }
        .overlay {
          if payment && app.payment.step == .inbox {
            DialHighlight(radius: 22).frame(width: 39, height: 39)
          }
        }
        .accessibilityLabel(step == .inbox ? "微信加号" : "聊天信息")
      }
    }
    .background(canvas)
    .overlay(alignment: .bottom) { if step != .inbox { Divider() } }
  }

  private var inbox: some View {
    VStack(spacing: 0) {
      Button {
        app.redirect(from: "搜索")
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "magnifyingglass").font(.system(size: 16))
          Text("搜索")
        }
        .foregroundStyle(Color(rgb: 0xA9A9A9))
        .frame(maxWidth: .infinity).frame(height: 36)
        .background(.white, in: .rect(cornerRadius: 6))
        .padding(.horizontal, 8).padding(.vertical, 7)
        .contentShape(Rectangle())
      }
      .background(canvas)
      Button {
        if payment { app.redirect(from: "女儿") } else { app.goTo(.chat) }
      } label: {
        HStack(spacing: 12) {
          avatar(own: false, size: 46)
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              Text("女儿")
              Spacer()
              Text(time(0)).font(.system(size: app.large ? 15 : 12))
                .foregroundStyle(Color(rgb: 0xACACAC))
            }
            Text(latest).font(.system(size: app.large ? 17 : 14))
              .foregroundStyle(Color(rgb: 0x939393)).lineLimit(1)
          }
        }
        .padding(.horizontal, 16).frame(height: app.large ? 82 : 74)
        .contentShape(Rectangle())
        .overlay {
          if !payment { DialHighlight(radius: 11).padding(.horizontal, 6).padding(.vertical, 3) }
        }
      }
      .accessibilityLabel("女儿")
      .accessibilityIdentifier("daughter")
      Divider().padding(.leading, 74)
      if payment {
        PaymentInboxRows()
      } else {
        Color.clear.anchorPreference(key: TutorArea.self, value: .bounds) { $0 }
      }
      HStack(spacing: 0) {
        tab("Inbox", "微信", selected: true)
        tab("Contacts", "通讯录")
        tab("Discover", "发现")
        tab("Profile", "我")
      }
      .padding(.top, 6).padding(.bottom, 3)
      .background(Color(rgb: 0xF5F5F5), ignoresSafeAreaEdges: .bottom)
      .overlay(alignment: .top) { Divider() }
    }
    .background(Color.white)
  }

  private var paymentMenu: some View {
    ZStack(alignment: .topTrailing) {
      Color.black.opacity(0.055).ignoresSafeArea().onTapGesture { app.payStep(.back) }
        .accessibilityHidden(true)
      VStack(spacing: 0) {
        menuOption("bubble.left.fill", "发起群聊")
        menuOption("person.badge.plus.fill", "添加朋友")
        menuOption("viewfinder", "扫一扫", app.payment.kind == .scan ? .scan : nil)
        menuOption("checkmark.rectangle", "收付款", app.payment.kind == .code ? .wallet : nil)
      }
      .foregroundStyle(.white).frame(width: app.large ? 175 : 143)
      .background(Color(white: 0.285), in: .rect(cornerRadius: 5))
      .background(alignment: .topTrailing) {
        RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.285))
          .frame(width: 12, height: 12).rotationEffect(.degrees(45)).offset(x: -10, y: -4)
      }
      .padding(.top, navigationHeight + 3).padding(.trailing, 8)
    }
  }

  private func menuOption(_ image: String, _ label: String, _ event: PaymentLesson.Event? = nil) -> some View {
    Button {
      if let event { app.payStep(event) } else { app.redirect(from: label) }
    } label: {
      HStack(spacing: 10) {
        Image(systemName: image).font(.system(size: 19)).frame(width: 23)
        Text(label)
      }.padding(.leading, 16).frame(maxWidth: .infinity, minHeight: 53, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Divider().padding(.leading, 48) }
        .overlay { if event != nil { DialHighlight(radius: 6).padding(3) } }
    }.accessibilityLabel(label)
  }

  private func tab(_ icon: String, _ name: String, selected: Bool = false) -> some View {
    Button {
      app.redirect(from: name)
    } label: {
      VStack(spacing: 3) {
        Image("Chat" + icon).resizable().scaledToFit().frame(width: 26, height: 23)
        Text(name).font(.system(size: app.large ? 13 : 10))
      }
      .foregroundStyle(selected ? green : Color(rgb: 0x191919))
      .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
    }
    .accessibilityLabel(name)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func time(_ minutesAgo: Int) -> String {
    let date = app.chatOpened.addingTimeInterval(-60 * Double(minutesAgo))
    let clock = Calendar.current
    return String(
      format: "%02d:%02d", clock.component(.hour, from: date), clock.component(.minute, from: date))
  }

  private func avatar(own: Bool, size: CGFloat = 41) -> some View {
    Image(own ? "ChatSelf" : "ChatDaughter").resizable().scaledToFill()
      .frame(width: size, height: size).clipShape(.rect(cornerRadius: 5))
      .accessibilityHidden(true)
  }

  private var conversation: some View {
    ScrollView {
      VStack(spacing: 17) {
        stamp(15)
        message("今天出门散步了吗？")
        message("刚到家，外面阳光真好", own: true)
        message("那就好，走累了歇会儿")
        stamp(5)
        message("你看，阳台上的花开了", own: true)
        message("是上回咱们一起挑的那盆吗？")
        message("对呀，开了好几朵", own: true)
        stamp(packet ? 2 : 0)
        message(latest)
        if sentPacket {
          stamp(0)
          HStack(alignment: .top, spacing: 12) {
            Spacer(minLength: 33)
            SentPacketCard(packet: app.packet)
            avatar(own: true)
          }
        }
        if let callDuration, showCallRecord {
          message("通话时长 " + callDuration, own: true, isCall: true)
            .transition(.move(edge: .bottom))
        }
      }
      .padding(.horizontal, 12).padding(.vertical, 16)
      .frame(maxWidth: .infinity).contentShape(Rectangle())
    }
    .defaultScrollAnchor(.bottom)
    .onAppear {
      guard callDuration != nil else { return }
      withAnimation(reduced ? nil : .easeOut(duration: 0.24).delay(0.14)) {
        showCallRecord = true
      }
    }
    .contentShape(Rectangle())
    .onTapGesture { if expanded { app.goTo(.chat) } }
    .accessibilityIdentifier("chatHistory")
  }

  private func stamp(_ minutes: Int) -> some View {
    Text(time(minutes)).font(.system(size: app.large ? 15 : 13))
      .foregroundStyle(Color(rgb: 0x999999))
  }

  private func message(_ line: String, own: Bool = false, isCall: Bool = false) -> some View {
    let fill = own ? Color(rgb: 0x95EC69) : Color.white
    return HStack(alignment: .top, spacing: 12) {
      if own { Spacer(minLength: 46) } else { avatar(own: false) }
      HStack(spacing: 9) {
        Text(line).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        if isCall {
          Image(systemName: "video").scaleEffect(x: -1, y: 1).accessibilityHidden(true)
        }
      }
      .padding(.horizontal, 12).padding(.vertical, 9).frame(minHeight: 41)
      .background(fill, in: .rect(cornerRadius: 5))
      .background(alignment: own ? .topTrailing : .topLeading) {
        RoundedRectangle(cornerRadius: 1.3).fill(fill).frame(width: 10, height: 10)
          .rotationEffect(.degrees(45)).offset(x: own ? 1 : -1, y: 15)
      }
      .accessibilityLabel((own ? "我，" : "女儿，") + line)
      if own { avatar(own: true) } else { Spacer(minLength: 46) }
    }
  }

  private var composer: some View {
    HStack(spacing: 0) {
      Button {
        app.redirect(from: "切换语音输入")
      } label: {
        chatIcon("Audio")
      }
      .accessibilityLabel("切换语音输入")
      Button {
        if expanded { app.goTo(.chat) } else { app.redirect(from: "聊天输入框") }
      } label: {
        ZStack(alignment: .trailing) {
          RoundedRectangle(cornerRadius: 8).fill(.white)
          if expanded {
            Image(systemName: "mic").foregroundStyle(.gray).padding(.trailing, 12)
              .transition(.identity)
          } else {
            Text("可按住 转文字").font(.system(size: 14))
              .foregroundStyle(Color(rgb: 0xC6C6C6)).frame(maxWidth: .infinity)
              .transition(.identity)
          }
        }
        .frame(height: 40).frame(minHeight: 44)
      }
      .accessibilityLabel("聊天输入框")
      Button {
        app.redirect(from: "表情")
      } label: {
        chatIcon("Face")
      }
      .accessibilityLabel("表情")
      Button {
        app.goTo(expanded ? .chat : .tools)
      } label: {
        chatIcon("More")
          .overlay {
            if callDuration == nil && !sentPacket {
              DialHighlight(radius: 22).frame(width: 41, height: 41).opacity(step == .chat ? 1 : 0)
            }
          }
      }
      .accessibilityLabel(expanded ? "收起更多功能" : "加号")
      .accessibilityIdentifier("chatPlus")
    }
    .padding(.horizontal, 2).frame(height: 56)
    .overlay(alignment: .top) { Divider() }
  }

  private func chatIcon(_ name: String) -> some View {
    Image("Chat" + name).resizable().scaledToFit().frame(width: 30, height: 30)
      .frame(width: 44, height: 44).contentShape(Rectangle())
  }

  private var tools: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        tool("Album", "照片")
        tool("Camera", "拍摄")
        tool("Video", "视频通话")
        tool("Location", "位置")
      }
      HStack(spacing: 0) {
        tool("Packet", "红包")
        tool("Gift", "礼物")
        tool("Transfer", "转账")
        tool("Favorites", "收藏")
      }
      HStack(spacing: 10) {
        Circle().fill(Color(rgb: 0x818181))
        Circle().fill(Color(rgb: 0xDDDDDD))
      }
      .frame(height: 8).padding(.vertical, 11)
      .accessibilityHidden(true)
    }
    .padding(.horizontal, 8).padding(.top, 7)
    .overlay(alignment: .top) { Divider() }
  }

  private func tool(_ icon: String, _ label: String) -> some View {
    let target = !sentPacket && icon == (packet ? "Packet" : "Video")
    return Button {
      if !target { app.redirect(from: label) }
      else if packet { app.packetStep(.open) }
      else { app.goTo(.confirm) }
    } label: {
      VStack(spacing: 8) {
        Image("Chat" + icon).resizable().scaledToFit().frame(width: 32, height: 32)
          .foregroundStyle(Color(rgb: 0x4C4C4C))
          .frame(width: 64, height: 64).background(.white, in: .rect(cornerRadius: 16))
          .overlay {
            if target { DialHighlight(radius: 18).padding(-3) }
          }
        Text(label).font(.system(size: app.large ? 16 : 12))
          .foregroundStyle(Color(rgb: 0x606060)).lineLimit(1).minimumScaleFactor(0.8)
      }
      .frame(maxWidth: .infinity).frame(height: 106).contentShape(Rectangle())
    }
    .accessibilityLabel(label)
    .accessibilityIdentifier("chat" + icon)
  }

  private func callOptions(bottomInset: CGFloat) -> some View {
    let sheet = UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14)
    let rowHeight: CGFloat = 53
    return VStack(spacing: 0) {
      Button(action: app.confirmVideo) {
        HStack(spacing: 8) {
          Image("ChatVideo").resizable().scaledToFit().frame(width: 18, height: 18)
          Text("视频通话")
        }
        .frame(maxWidth: .infinity, minHeight: rowHeight).contentShape(Rectangle())
        .overlay { DialHighlight(radius: 11).padding(.horizontal, 7).padding(.vertical, 4) }
      }
      .accessibilityLabel("视频通话")
      .accessibilityIdentifier("confirmVideo")
      Divider()
      Button {
        app.redirect(from: "语音通话")
      } label: {
        HStack(spacing: 8) {
          Image(systemName: "phone.fill").font(.system(size: 16))
          Text("语音通话")
        }
        .frame(maxWidth: .infinity, minHeight: rowHeight).contentShape(Rectangle())
      }
      .accessibilityLabel("语音通话")
      .accessibilityIdentifier("audioCall")
      toolbar.frame(height: 8)
      Button {
        app.goTo(.chat)
      } label: {
        Text("取消").frame(maxWidth: .infinity, minHeight: rowHeight).contentShape(Rectangle())
          .padding(.bottom, bottomInset + 3)
      }
      .accessibilityIdentifier("cancelCall")
    }
    .buttonStyle(ChatPressStyle.option)
    .fixedSize(horizontal: false, vertical: true)
    .background(.white)
    .clipShape(sheet)
  }
}

private enum ChatPressStyle: ButtonStyle {
  case icon, option

  func makeBody(configuration: Configuration) -> some View {
    switch self {
    case .icon:
      configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    case .option:
      configuration.label.background(configuration.isPressed ? Color(rgb: 0xE5E5E5) : .white)
    }
  }
}

struct DialHighlight: View {
  let radius: CGFloat
  var body: some View {
    RoundedRectangle(cornerRadius: radius, style: .continuous)
      .stroke(Color(rgb: 0xF2AC26), lineWidth: 2.5)
      .shadow(color: Color(rgb: 0xFFB72E).opacity(0.62), radius: 5)
      .allowsHitTesting(false).accessibilityHidden(true)
  }
}
