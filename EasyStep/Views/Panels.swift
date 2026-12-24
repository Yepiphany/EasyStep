import SwiftUI

struct PanelView: View {
  let panel: Panel
  @Environment(Practice.self) private var app
  @State private var questionHeight: CGFloat?
  var heading: String? {
    switch panel {
    case .challenge: "独立挑战"
    case .settings: "设置"
    case .source: nil
    case .denied: "相机不可用"
    case .pause: "已暂停"
    case .exit: "结束练习？"
    case .fault: "镜头暂不可用"
    case .help: "语音助手"
    case .fixed: "您想问什么？"
    case .ask: "自己提问"
    case .review: "核对问题"
    case .clear: "清空练习记录？"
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
      case .challenge:
        RowAction("切换镜头", "book") { app.choose(.flip, challenge: true) }
        RowAction("恢复画面", "cup.and.saucer") { app.choose(.recover, challenge: true) }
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
        Toggle("长按先显示帮助菜单", isOn: $model.menuFirst).frame(minHeight: 52)
        Divider()
        Text("EasyStep 陪练").font(.headline)
        Text("点按头像重听，长按提问，拖动换位置。点右上角的小窗可以交换大小窗。")
        Text("自由练习时，助手只在您提问后回答。轻点头像选问题，回答后可轻点重听。")
        Text(Classifier.configured ? "在线提问使用同济 DeepSeek。发送前请核对问题和练习状态。" : "未配置在线服务，可以使用固定帮助。")
          .foregroundStyle(Color.muted)
      case .pause:
        Text(app.lesson.goal).font(.headline)
        Text(app.lesson.source + " · " + app.lesson.mode).foregroundStyle(Color.muted)
        Action("继续练习") { app.resume() }
        Action("点选帮助", .soft) { app.resume(openHelp: true) }
        Action("重新开始", .outlined) { app.retry() }
        Action("结束练习", .danger) { app.show(.exit) }
      case .exit:
        Action("结束练习") { app.finish(.quit) }
        if app.lesson.topic != .free {
          Action("换个目标", .outlined) { app.finish(.changed) }
        }
        Action("继续练习", .plain) { app.resume() }
      case .fault:
        Action("重试") { app.resume() }
        Action("用样例重新练习", .outlined) { app.retry(sample: true) }
        Action("结束练习", .danger) { app.finish(.limited) }
      case .help: help
      case .fixed:
        if app.offline {
          Text("AI 暂不可用，请直接选问题。").foregroundStyle(Color.danger)
            #if DEBUG
              .accessibilityValue(app.testIntent)
            #endif
        }
        Action("给家人看东西", .outlined) { app.answer(.show_item, explicit: true) }
        Action("保持画面关闭", .outlined) { app.answer(.stay_off) }
        Action("切回自己", .outlined) { app.answer(.show_self, explicit: true) }
        Action("挂断了吗？", .outlined) { app.answer(.call_status) }
        Action("静音了吗？", .outlined) { app.answer(.sound_status) }
        Action("换一种帮助", .plain) { app.show(.help) }
      case .ask:
        TextField("请勿填写个人信息", text: $model.input, axis: .vertical)
          .lineLimit(2...5).padding().background(Color.mist, in: .rect(cornerRadius: 15))
          .accessibilityLabel("您的问题")
        Action("核对问题") { app.review() }
        Action("语音提问", .soft, icon: "mic") { app.listen() }
        ForEach(["想给家人看花，怎么黑了？", "我不想让她看见我。", "怎么还是我？"], id: \.self) { line in
          Button(line) {
            app.input = line
            app.review()
          }.frame(minHeight: 44).foregroundStyle(Color.pine)
        }
      case .review:
        Text(app.input).padding().frame(maxWidth: .infinity, alignment: .leading).background(
          Color.mist, in: .rect(cornerRadius: 15))
        let a = app.lesson
        let recent = [
          "start": "刚开始", "mute": "关麦克风", "unmute": "开麦克风", "open": "开摄像头", "close": "关摄像头",
          "flip": "切换镜头",
        ]
        Text("\(a.topic.name) · \(a.direction)" + (a.on ? "" : a.rear ? "（记住后置）" : "（记住前置）"))
        Text((a.muted ? "麦克风已关" : "麦克风已开") + " · " + (recent[a.last] ?? "刚开始") + " · 一级解释")
        let local = Question.localBoundary(app.input) != nil
        Text(local ? "这句可以在本机处理，无需发送。" : "只发送以上问题和状态给同济模型服务，不发送录音或画面。").foregroundStyle(Color.muted)
        Action(local ? "在本机回答" : "确认发送") { app.submit() }
        Action("修改问题", .outlined) { app.show(.ask) }
        Action("取消", .plain) { app.show(nil) }
      case .clear:
        Text("本机练习和统计会一并删除。")
        Action("确认清空", .danger) {
          app.history.clear()
          app.show(nil)
        }
        Action("保留记录", .outlined) { app.show(nil) }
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

  @ViewBuilder var help: some View {
    if app.lesson.challenge && app.lesson.highest == 0 {
      Text("收到提示后，本次算辅助完成。").foregroundStyle(Color(rgb: 0x814116))
    }
    if app.hint?.choices == true {
      if app.hint?.line.contains("声音") == true {
        Action("画面", .outlined) { app.answer(.what_changed) }
        Action("声音", .outlined) { app.answer(.sound_status) }
      } else {
        Action("保持关闭", .outlined) { app.answer(.stay_off) }
        Action("展示东西", .outlined) { app.answer(.show_item, explicit: true) }
      }
    }
    if app.lesson.keepOff {
      Action(app.lesson.topic == .free ? "继续自由练习" : "继续原任务", .outlined) {
        app.lesson.keepOff = false
        app.hint = nil
        app.show(nil)
        app.playGuide()
      }
    }
    if app.mayMeasure { MotionPanel(preview: app.preview) }
    Action("语音提问", icon: "mic") { app.listen() }
    RowAction("刚才怎么了？", "message") { app.present(app.lesson.teaching(1)) }
    RowAction("给我提示", "lightbulb") { app.present(app.lesson.teaching(2)) }
    RowAction("告诉我点哪里", "hand.point.up.left") { app.present(app.lesson.teaching(3)) }
    Action("自己提问", .soft, icon: "text.bubble") { app.show(.ask) }
    Action("直接选问题", .plain) { app.show(.fixed) }
  }
}

struct MotionPanel: View {
  @Environment(Practice.self) private var app
  @ObservedObject var preview: Preview
  var body: some View {
    if !preview.motionAvailable {
      Text("本机不支持转动检测").foregroundStyle(Color.muted)
    } else if app.motion {
      Text(preview.movement).font(.headline)
      Action("停止检测", .soft) {
        preview.stopMotion()
        app.voice.stop()
        app.motion = false
      }
    } else {
      Action("查看手机转动", .soft) {
        app.motion = true
        preview.observeMotion()
      }
    }
  }
}
