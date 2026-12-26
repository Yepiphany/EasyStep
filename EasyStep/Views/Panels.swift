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
        if !app.voice.caption.isEmpty {
          Text(app.voice.caption).accessibilityIdentifier("speechCaption")
        }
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
        if QwenTutor.configured {
          Text("千问会根据练习状态提供语音引导。轻点头像，看到绿圈就可以说话。停顿约 3 秒或点“说完了”，问题录音和练习状态会自动发给阿里云千问。")
          Text("录音时再点头像可以取消。不会发送画面，请勿说出个人信息。")
            .foregroundStyle(Color.muted)
        } else {
          Text("千问未配置或凭证已过期，在线引导和问答暂不可用。")
        }
        Text("拖动头像可以换位置。自由练习时，\(TutorOrb.name)只在您提问后回答。点右上角的小窗可以交换大小窗。")
      case .pause:
        Text(app.lesson.topic.name).font(.headline)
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
        if QwenTutor.configured {
          Text("在线提问会将问题和练习状态发给阿里云千问。").foregroundStyle(Color.muted)
        }
        Action("发送") { app.submit() }
        if QwenTutor.configured {
          Action("重新说", .soft, icon: "mic") { app.listen() }
        }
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
