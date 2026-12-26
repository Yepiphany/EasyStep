import SwiftUI

/// Local practice screens only. No contacts, chat history, or calls leave the app.
struct WeChatPractice: View {
  @Environment(Practice.self) private var app
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var correction: String?
  @State private var opened = Date()

  private var step: DialStep { app.dialStep }
  private var expanded: Bool { step == .tools }
  private let canvas = Color(rgb: 0xEDEDED)
  private let toolbar = Color(rgb: 0xF7F7F7)
  private let green = Color(rgb: 0x07C160)
  private var latest: String {
    switch app.selectedTopic {
    case .flip: "打个视频吧，我想看看花"
    case .recover: "再打个视频吧，刚才看不到画面"
    case .free: "这会儿有空，咱们视频聊聊吧"
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 0) {
        navigation
        if step == .inbox {
          inbox
        } else {
          conversation
        }
      }
      .accessibilityHidden(step == .confirm)
      .overlay {
        if step == .confirm {
          Color.black.opacity(0.5).ignoresSafeArea(edges: .top)
            .onTapGesture { move(.tools) }
            .accessibilityHidden(true)
        }
      }
      if step != .inbox {
        instruction.background(step == .confirm ? Color.black.opacity(0.5) : Color.clear)
        if step == .confirm {
          callOptions.transition(.move(edge: .bottom))
        } else {
          composer
          if expanded { tools.transition(.move(edge: .bottom)) }
        }
      }
    }
    .font(.system(size: app.large ? 21 : 17))
    .foregroundStyle(Color(rgb: 0x191919))
    .background(canvas.ignoresSafeArea())
    .onChange(of: step) { correction = nil }
    .accessibilityAction(.escape) {
      if step == .confirm { move(.tools) } else { back() }
    }
  }

  private func move(_ step: DialStep) {
    let animation: Animation? =
      reduced || step == .inbox || self.step == .inbox
      ? nil : .easeOut(duration: 0.2)
    withAnimation(animation) { app.goTo(step) }
  }

  private func back() {
    if step == .inbox { app.navigate(.home) } else { move(.inbox) }
  }

  private func redirect(_ message: String? = nil) {
    correction = message ?? "请看金色光圈。" + step.instruction
    if app.selectedTopic != .free { app.voice.say(Hint(correction ?? step.instruction)) }
  }

  private var navigation: some View {
    ZStack {
      Text(step == .inbox ? "微信" : "女儿")
        .font(.system(size: app.large ? 22 : 17, weight: .medium))
        .accessibilityAddTraits(.isHeader)
      HStack {
        Button(action: back) {
          Image(systemName: "chevron.left").font(.system(size: 19, weight: .regular))
            .frame(width: 48, height: 46).contentShape(Rectangle())
        }
        .accessibilityLabel(step == .inbox ? "返回练习首页" : "返回微信列表")
        .accessibilityIdentifier("chatBack")
        Spacer()
        Button {
          redirect()
        } label: {
          Image(systemName: step == .inbox ? "plus.circle" : "ellipsis")
            .font(.system(size: step == .inbox ? 20 : 19, weight: .regular))
            .frame(width: 48, height: 46).contentShape(Rectangle())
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
        redirect()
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
        move(.chat)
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
        .overlay { DialHighlight(radius: 11).padding(.horizontal, 6).padding(.vertical, 3) }
      }
      .accessibilityLabel("女儿")
      .accessibilityIdentifier("daughter")
      Divider().padding(.leading, 74)
      instruction.padding(.top, 14)
      Spacer(minLength: 0)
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

  private func tab(_ icon: String, _ name: String, selected: Bool = false) -> some View {
    Button {
      redirect()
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
    let date = opened.addingTimeInterval(-60 * Double(minutesAgo))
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
        stamp(0)
        message(latest)
      }
      .padding(.horizontal, 12).padding(.vertical, 16)
      .frame(maxWidth: .infinity).contentShape(Rectangle())
    }
    .defaultScrollAnchor(.bottom)
    .contentShape(Rectangle())
    .onTapGesture { if expanded { move(.chat) } }
    .accessibilityIdentifier("chatHistory")
  }

  private func stamp(_ minutes: Int) -> some View {
    Text(time(minutes)).font(.system(size: app.large ? 15 : 13))
      .foregroundStyle(Color(rgb: 0x999999))
  }

  private func message(_ line: String, own: Bool = false) -> some View {
    let fill = own ? Color(rgb: 0x95EC69) : Color.white
    return HStack(alignment: .top, spacing: 12) {
      if own { Spacer(minLength: 46) } else { avatar(own: false) }
      Text(line).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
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
        redirect()
      } label: {
        chatIcon("Audio")
      }
      .accessibilityLabel("切换语音输入")
      Button {
        if expanded { move(.chat) } else { redirect() }
      } label: {
        ZStack(alignment: .trailing) {
          RoundedRectangle(cornerRadius: 8).fill(.white)
          if expanded {
            Image(systemName: "mic").foregroundStyle(.gray).padding(.trailing, 12)
          } else {
            Text("可按住 转文字").font(.system(size: 14))
              .foregroundStyle(Color(rgb: 0xC6C6C6)).frame(maxWidth: .infinity)
          }
        }
        .frame(height: 40).frame(minHeight: 44)
      }
      .accessibilityLabel("聊天输入框")
      Button {
        redirect()
      } label: {
        chatIcon("Face")
      }
      .accessibilityLabel("表情")
      Button {
        move(expanded ? .chat : .tools)
      } label: {
        chatIcon("More")
          .overlay { if step == .chat { DialHighlight(radius: 22).frame(width: 41, height: 41) } }
      }
      .accessibilityLabel(expanded ? "收起更多功能" : "加号")
      .accessibilityIdentifier("chatPlus")
    }
    .padding(.horizontal, 2).frame(height: 56)
    .background(toolbar, ignoresSafeAreaEdges: .bottom)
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
    .background(toolbar, ignoresSafeAreaEdges: .bottom)
    .overlay(alignment: .top) { Divider() }
  }

  private func tool(_ icon: String, _ label: String) -> some View {
    let video = icon == "Video"
    return Button {
      if video { move(.confirm) } else { redirect() }
    } label: {
      VStack(spacing: 8) {
        Image("Chat" + icon).resizable().scaledToFit().frame(width: 32, height: 32)
          .foregroundStyle(Color(rgb: 0x4C4C4C))
          .frame(width: 64, height: 64).background(.white, in: .rect(cornerRadius: 16))
          .overlay {
            if video && step == .tools { DialHighlight(radius: 18).padding(-3) }
          }
        Text(label).font(.system(size: app.large ? 16 : 12))
          .foregroundStyle(Color(rgb: 0x606060)).lineLimit(1).minimumScaleFactor(0.8)
      }
      .frame(maxWidth: .infinity).frame(height: 106).contentShape(Rectangle())
    }
    .accessibilityLabel(label)
    .accessibilityIdentifier(video ? "chatVideo" : "chat" + icon)
  }

  private var callOptions: some View {
    VStack(spacing: 0) {
      Button(action: app.confirmVideo) {
        HStack(spacing: 8) {
          Image("ChatVideo").resizable().scaledToFit().frame(width: 18, height: 18)
          Text("视频通话")
        }
        .frame(maxWidth: .infinity).frame(height: 56).contentShape(Rectangle())
        .overlay { DialHighlight(radius: 11).padding(.horizontal, 7).padding(.vertical, 4) }
      }
      .accessibilityLabel("视频通话")
      .accessibilityIdentifier("confirmVideo")
      Divider()
      Button {
        redirect("语音通话只能听声音。请点上面的“视频通话”。")
      } label: {
        HStack(spacing: 8) {
          Image(systemName: "phone.fill").font(.system(size: 16))
          Text("语音通话")
        }
        .frame(maxWidth: .infinity).frame(height: 54).contentShape(Rectangle())
      }
      .accessibilityLabel("语音通话")
      .accessibilityIdentifier("audioCall")
      toolbar.frame(height: 8)
      Button {
        move(.tools)
      } label: {
        Text("取消").frame(maxWidth: .infinity, minHeight: 56).contentShape(Rectangle())
      }
      .accessibilityIdentifier("cancelCall")
    }
    .background(.white)
    .clipShape(.rect(topLeadingRadius: 14, topTrailingRadius: 14))
    .background(alignment: .bottom) {
      Color.clear.frame(height: 10).background(.white, ignoresSafeAreaEdges: .bottom)
    }
    .accessibilityAddTraits(.isModal)
  }

  private var instruction: some View {
    HStack(alignment: .center, spacing: 11) {
      Image("Brand").resizable().scaledToFill().frame(width: 48, height: 48).clipShape(.circle)
        .overlay {
          Circle().stroke(
            app.voice.phase == .speaking ? Color(rgb: 0x359DFF) : Color.white, lineWidth: 2
          )
          .padding(-2).shadow(color: .black.opacity(0.14), radius: 4)
        }
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 5) {
          if app.voice.phase == .speaking {
            Image(systemName: "waveform").accessibilityHidden(true)
          }
          Text(TutorOrb.name)
          Spacer(minLength: 4)
          Text("模拟练习  \(step.rawValue + 1)/\(DialStep.allCases.count)")
            .font(.system(size: app.large ? 15 : 13)).foregroundStyle(.white.opacity(0.8))
        }
        .font(.system(size: app.large ? 17 : 15, weight: .semibold))
        .foregroundStyle(Color(rgb: 0x9CD4FF))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dialProgress")
        .accessibilityValue(app.voice.phase == .speaking ? "正在播报" : "文字提示")
        Text(correction ?? step.instruction)
          .font(.system(size: app.large ? 21 : 17, weight: .medium))
          .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("dialHint")
      }
      .padding(.vertical, 11).padding(.horizontal, 14)
      .background(Color(rgb: 0x172B30), in: .rect(cornerRadius: 17))
      .foregroundStyle(.white)
      .transaction { $0.animation = nil }
    }
    .frame(maxWidth: 460)
    .padding(.horizontal, 16).padding(.vertical, 12)
  }
}

private struct DialHighlight: View {
  let radius: CGFloat
  var body: some View {
    RoundedRectangle(cornerRadius: radius, style: .continuous)
      .stroke(Color(rgb: 0xF2AC26), lineWidth: 2.5)
      .shadow(color: Color(rgb: 0xFFB72E).opacity(0.62), radius: 5)
      .allowsHitTesting(false).accessibilityHidden(true)
  }
}
