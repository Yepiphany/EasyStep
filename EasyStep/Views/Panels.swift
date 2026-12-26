import SwiftUI

struct PanelView: View {
  let panel: Panel
  @Environment(Practice.self) private var app
  @State private var questionHeight: CGFloat?
  var heading: String? {
    switch panel {
    case .settings: "设置"
    case .source: nil
    case .denied: "相机不可用"
    case .pause: "已暂停"
    case .exit: "结束通话？"
    case .fault: "镜头暂不可用"
    case .ask: "输入问题"
    case .review: app.recording == nil ? "核对问题" : "核对语音"
    }
  }
  var body: some View {
    Group {
      if panel == .ask {
        // Keep a single TextField alive when the keyboard changes the available height.
        ScrollView {
          content.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
            questionHeight = $0
          }
        }
        .frame(maxHeight: questionHeight)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
      } else {
        ViewThatFits(in: .vertical) {
          content.fixedSize(horizontal: false, vertical: true)
          ScrollView { content }
        }
      }
    }
    .background(Color.paper, in: RoundedRectangle(cornerRadius: 26))
    .padding(.horizontal, 6).padding(.bottom, 4)
  }
  var content: some View {
    @Bindable var model = app
    return VStack(alignment: .leading, spacing: 12) {
      HStack {
        if let heading {
          Text(heading).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        }
        if panel == .source && app.busy { ProgressView() }
        Spacer()
        if panel != .fault {
          Button {
            app.dismiss()
          } label: {
            Image(systemName: "xmark").frame(width: 44, height: 44).background(
              Color.mist, in: .circle)
          }.accessibilityLabel("关闭").disabled(app.busy)
        }
      }
      if !app.warning.isEmpty { Text(app.warning).foregroundStyle(Color.danger) }
      switch panel {
      case .source:
        sourceButton("用样例画面", icon: "photo") { app.begin(live: false) }
        sourceButton("用本机镜头", icon: "camera") { app.selectCamera() }
      case .denied:
        Action("改用样例") { app.begin(live: false) }
        Action("前往系统设置", .outlined) {
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
          }
        }
      case .settings:
        Toggle("放大文字", isOn: $model.large).frame(minHeight: 52)
        Divider()
        Text(TutorOrb.title).font(.headline)
        Text("轻点头像，看到绿圈就可以说话。再点一次可以取消，拖动头像可以换位置。")
        Text("自由练习时，\(TutorOrb.name)只在您提问后回答。点右上角的小窗可以交换大小窗。")
        if Classifier.configured {
          Toggle("千问语音提问", isOn: $model.qwenVoice).frame(minHeight: 52)
          Text(app.qwenVoice
            ? "说完后可以试听。点“发送语音”才会把这次录音和练习状态发给阿里云千问。请勿说出个人信息。"
            : "语音在本机转成文字。在线提问只向阿里云千问发送您确认的文字和练习状态。")
            .foregroundStyle(Color.muted)
        } else {
          Text("千问未配置或凭证已过期，仍可使用本机语音指引。").foregroundStyle(Color.muted)
        }
      case .pause:
        Text(app.lesson.goal).font(.headline)
        Text(app.lesson.source).foregroundStyle(Color.muted)
        Action("继续通话") { app.resume() }
        Action("重新开始", .outlined) { app.choose(app.lesson.topic) }
        Action("结束通话", .danger) { app.show(.exit) }
      case .exit:
        Action("结束通话") { app.finish() }
        Action("继续通话", .plain) { app.resume() }
      case .fault:
        Action("重试") { app.resume() }
        Action("用样例重新开始", .outlined) { app.choose(app.lesson.topic, sample: true) }
        Action("结束通话", .danger) { app.finish() }
      case .ask:
        TextField("请勿填写个人信息", text: $model.input, axis: .vertical)
          .lineLimit(2...5).padding().background(Color.mist, in: .rect(cornerRadius: 15))
          .accessibilityLabel("您的问题")
        Action("核对问题") { app.review() }
        Action("重新说", .soft, icon: "mic") { app.listen() }
      case .review:
        if let recording = app.recording {
          let previewing = app.voice.phase == .speaking
          Action(previewing ? "停止试听" : "试听录音", .soft, icon: previewing ? "stop.fill" : "play.fill") {
            if previewing { app.voice.stop() }
            else { app.voice.say(Hint("试听录音"), pcm: recording, sampleRate: 16_000) }
          }
        } else {
          Text(app.input).padding().frame(maxWidth: .infinity, alignment: .leading).background(
            Color.mist, in: .rect(cornerRadius: 15))
        }
        if app.route == .weChat {
          Text("\(app.selectedTopic.name) · \(app.dialStep.screen) · 尚未通话")
        } else {
          let a = app.lesson
          let recent = [
            "start": "刚开始", "mute": "关麦克风", "unmute": "开麦克风", "open": "开摄像头", "close": "关摄像头",
            "flip": "切换镜头",
          ]
          Text("\(a.topic.name) · \(a.direction)" + (a.on ? "" : a.rear ? "（记住后置）" : "（记住前置）"))
          Text((a.muted ? "麦克风已关" : "麦克风已开") + " · " + (recent[a.last] ?? "刚开始") + " · 一级解释")
        }
        if app.recording != nil {
          Text("将把本次录音和以上练习状态发给阿里云千问，不发送画面。录音里有个人信息时请取消。")
            .foregroundStyle(Color.muted)
          Action("发送语音") { app.submit() }
          Action("重新说", .outlined) { app.listen() }
          Action("改用文字", .soft) { app.show(.ask) }
        } else {
          let local = app.localIntent(app.input) != nil || app.localCommand(app.input) != nil
          Text(local ? "这句可以在本机处理，无需发送。" : "只发送以上问题和状态给阿里云千问，不发送录音或画面。")
            .foregroundStyle(Color.muted)
          Action(local ? "在本机回答" : "确认发送") { app.submit() }
          Action("修改问题", .outlined) { app.show(.ask) }
        }
        Action("取消", .plain) { app.show(nil) }
      }
    }.padding(20)
  }
  private func sourceButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      VStack(spacing: 18) {
        Image(systemName: icon).font(.system(size: 54, weight: .medium))
          .foregroundStyle(Color.pine).accessibilityHidden(true)
        Text(title).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.55)
      }
      .padding(12).frame(width: 212, height: 212)
      .background(Color.mist, in: .rect(cornerRadius: 26))
      .contentShape(Rectangle())
    }
    .disabled(app.busy)
    .frame(maxWidth: .infinity)
  }
}
