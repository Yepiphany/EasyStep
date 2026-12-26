import SwiftUI

struct PanelView: View {
  let panel: Panel
  @Environment(Practice.self) private var app
  @State private var questionHeight: CGFloat?
  var heading: String? {
    switch panel {
    case .settings: "设置"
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
        if panel == .pause && app.busy { ProgressView() }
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
      case .denied:
        Action("改用样例") { app.useSample() }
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
          Text("\(TutorOrb.name)会根据练习状态在线提供语音引导。轻点头像，看到绿圈就可以说话。只有点“说完了”，录音和练习状态才会通过网络发给\(TutorOrb.name)。")
          Text("每次最多录 30 秒。点“取消”或再点头像可放弃录音。不会发送画面，请勿说出个人信息。")
            .foregroundStyle(Color.muted)
        } else {
          Text("\(TutorOrb.name)暂时无法提供语音引导和问答，您仍可继续练习。")
        }
        Text("拖动头像可以换位置。自由练习开始时，\(TutorOrb.name)会做简短介绍，之后只在您提问时回答。点右上角的小窗可以交换大小窗。")
      case .pause:
        Text(app.lesson.topic.name).font(.headline)
        Text(app.lesson.source).foregroundStyle(Color.muted)
        Group {
          Action("继续通话") { app.resume() }
          if app.lesson.topic.startsInCall {
            if app.lesson.live {
              Action("用样例画面", .outlined, icon: "photo") { app.useSample() }
            } else {
              Action("用本机镜头", .outlined, icon: "camera") { app.selectCamera() }
            }
          }
          Action("重新开始", .outlined) { app.choose(app.lesson.topic, live: app.lesson.live) }
          Action("结束通话", .danger) { app.show(.exit) }
        }.disabled(app.busy)
      case .exit:
        Action("结束通话") { app.finish() }
        Action("继续通话", .plain) { app.resume() }
      case .fault:
        Action("重试") { app.resume() }
        Action("用样例重新开始", .outlined) { app.choose(app.lesson.topic) }
        Action("结束通话", .danger) { app.finish() }
      case .ask:
        TextField("请勿填写个人信息", text: $model.input, axis: .vertical)
          .lineLimit(2...5).padding().background(Color.mist, in: .rect(cornerRadius: 15))
          .accessibilityLabel("您的问题")
        if QwenTutor.configured {
          Text("点“发送”后，问题和练习状态会通过网络发给\(TutorOrb.name)。").foregroundStyle(Color.muted)
        }
        Action("发送") { app.submit() }
        if QwenTutor.configured {
          Action("重新说", .soft, icon: "mic") { app.listen() }
        }
      }
    }.padding(20)
  }
}
