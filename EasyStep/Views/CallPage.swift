import SwiftUI

struct CallPage: View {
  @Environment(Practice.self) private var app
  var body: some View {
    GeometryReader { g in
      let w = g.size.width
      let h = g.size.height
      let top = max(h * 0.0986, h > 750 ? 82 : 48)
      let key = min(78, max(46, min(w * 0.1627, h * 0.081)))
      let firstRow = h * 0.706
      let rowHeight = h * 0.132
      ZStack(alignment: .topLeading) {
        Color.black
        if app.panel?.coversCamera != true {
          pane(own: app.swapped, w: w, h: h, small: false)
          LinearGradient(
            stops: [
              .init(color: .black.opacity(0.72), location: 0),
              .init(color: .clear, location: 0.26), .init(color: .clear, location: 0.57),
              .init(color: .black.opacity(0.72), location: 0.81),
              .init(color: .black.opacity(0.91), location: 1),
            ],
            startPoint: .top, endPoint: .bottom
          ).allowsHitTesting(false)
          pane(own: !app.swapped, w: w / 4, h: h / 4, small: true).offset(
            x: w * 0.73, y: top + max(32, h * 0.05))
          topBar.frame(width: w).position(x: w / 2, y: top)
          if app.busy { ProgressView().tint(.white).position(x: w / 2, y: h / 2) }
          if app.motion && app.mayMeasure && app.panel == nil {
            MovementBadge(preview: app.preview).position(x: w / 2, y: h * 0.66)
          }
          if app.lesson.topic == .dial && !app.voice.phase.showsControls {
            Button {
              app.finish(showResult: true)
            } label: {
              HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                Text("已接通")
                Color.white.opacity(0.5).frame(width: 1, height: 20)
                Text("完成练习")
                Image(systemName: "chevron.right").font(.subheadline.bold())
              }
              .font(.headline).foregroundStyle(.white)
              .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
              .lineLimit(1).minimumScaleFactor(0.8)
              .padding(.horizontal, 16).frame(minHeight: 54)
              .background(Color.pine, in: Capsule())
            }
            .accessibilityLabel("已接通，完成练习")
            .accessibilityIdentifier("finishDial")
            .position(x: w / 2, y: h * 0.66)
          }
          let a = app.lesson
          let d = key
          Group {
            keyButton(
              "mic", "mic.fill", label: a.muted ? "麦克风已关" : "麦克风已开", off: a.muted, diameter: d,
              mark: .mic
            ) { app.operate(.mic) }
            .position(x: w * 0.204, y: firstRow + rowHeight / 2)
            keyButton(
              "speaker", "speaker.wave.2.fill", label: app.speaker ? "扬声器已开" : "扬声器已关",
              off: !app.speaker, diameter: d
            ) { app.auxiliary("speaker") }
            .position(x: w / 2, y: firstRow + rowHeight / 2)
            keyButton(
              "video", "video.fill", label: a.on ? "摄像头已开" : "摄像头已关", off: !a.on, diameter: d,
              mark: .camera
            ) { app.operate(.camera) }
            .position(x: w * 0.796, y: firstRow + rowHeight / 2)
            keyButton("effect", "person.crop.rectangle", diameter: d) { app.auxiliary("effect") }
              .position(x: w * 0.204, y: firstRow + rowHeight * 1.5)
            keyButton("hang", "phone.down.fill", diameter: d) {
              app.finish(showResult: true)
            }
            .position(x: w / 2, y: firstRow + rowHeight * 1.5)
            keyButton("flip", "arrow.triangle.2.circlepath", diameter: d, mark: .flip) {
              app.operate(.flip)
            }
            .disabled(!a.on || app.busy).opacity(a.on && !app.busy ? 1 : 0.36)
            .position(x: w * 0.796, y: firstRow + rowHeight * 1.5)
          }
        }
      }
      .frame(width: w, height: h).clipped()
      .anchorPreference(
        key: TutorArea.self,
        value: .rect(CGRect(x: 0, y: top + 40, width: w, height: firstRow - top - 56))
      ) { $0 }
    }.ignoresSafeArea().background(.black)
  }
  var topBar: some View {
    HStack {
      Button {
        app.pause()
      } label: {
        Image(systemName: "rectangle.on.rectangle").frame(width: 48, height: 48).contentShape(
          Rectangle())
      }
      .accessibilityLabel("暂停通话").accessibilityIdentifier("pause")
      Spacer()
      TimelineView(.periodic(from: .now, by: 1)) { _ in
        let now = ProcessInfo.processInfo.systemUptime
        let seconds = Int(app.accumulated + max(0, now - (app.runningSince ?? now)))
        Text(String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60))
          .monospacedDigit().font(.system(size: app.large ? 22 : 17, weight: .semibold))
      }
      Spacer()
      if app.mayMeasure && app.preview.motionAvailable {
        Button {
          app.toggleMotion()
        } label: {
          Image(systemName: "gyroscope").frame(width: 48, height: 48)
            .foregroundStyle(app.motion ? Color.mint : Color.white)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(app.motion ? "停止转动检测" : "查看手机转动")
        .disabled(app.busy)
      } else {
        Image(systemName: "plus").frame(width: 48, height: 48)
          .accessibilityLabel("通话加号，暂不可用")
      }
    }.font(.system(size: 21)).foregroundStyle(.white).padding(.horizontal, 6).shadow(radius: 3)
  }
  @ViewBuilder func pane(own: Bool, w: CGFloat, h: CGFloat, small: Bool) -> some View {
    let a = app.lesson
    let description = own ? "\(a.source)，\(a.direction)" : "对方画面"
    let feed = ZStack {
      if !own {
        RadialGradient(
          colors: [Color(rgb: 0x748784), Color(rgb: 0x364946)], center: .init(x: 0.79, y: 0.25),
          startRadius: 0, endRadius: h * 0.86)
        Image(systemName: "person.crop.circle.fill").resizable().scaledToFit().foregroundStyle(
          .white.opacity(0.57)
        )
        .frame(width: w * (small ? 0.54 : 0.38))
        .offset(y: h * 0.032)
      } else if !a.on {
        Color(rgb: 0x222426)
        VStack(spacing: 5) {
          Image(systemName: "video.slash").font(.title3)
          Text("画面已关").font(.system(size: small ? 15 : 20, weight: .medium)).minimumScaleFactor(
            0.7)
        }.foregroundStyle(.white)
      } else if a.live {
        CameraFeed(preview: app.preview, effect: app.clean)
      } else {
        Image(a.art + (app.clean ? "CleanFrame" : "Frame")).resizable().scaledToFill()
      }
    }.frame(width: w, height: h).clipShape(.rect(cornerRadius: small ? 10 : 0))
      .overlay {
        if small { RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.32), lineWidth: 1) }
      }
      .contentShape(Rectangle())
    if small {
      Button {
        app.auxiliary("swap")
      } label: {
        feed
      }
      .accessibilityLabel("\(description)，轻点交换大小窗")
      .accessibilityIdentifier("inset")
    } else {
      feed
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(description)
        .accessibilityIdentifier("mainFeed")
    }
  }

  func keyButton(
    _ id: String, _ symbol: String, label: String = "", off: Bool = false, diameter d: CGFloat,
    mark: Control? = nil, action: @escaping () -> Void
  ) -> some View {
    let lit = mark != nil && app.highlight == mark
    let actionName = ["effect": "切换背景效果", "hang": "挂断", "flip": "切换镜头"][id] ?? label
    let on =
      off
      ? ["mic": "mic.slash.fill", "speaker": "speaker.slash.fill", "video": "video.slash.fill"][id]
        ?? symbol : symbol
    let bg: Color =
      id == "hang"
      ? Color(rgb: 0xC13E40)
      : off || (id == "effect" && app.clean)
        ? Color(rgb: 0x393939) : label.isEmpty ? .clear : Color(rgb: 0xC8C8C8)
    return Button(action: action) {
      Image(systemName: on)
        .font(.system(size: d * 0.39, weight: .medium))
        .foregroundStyle(label.isEmpty || off ? .white : .black)
        .frame(width: d, height: d).background(bg, in: .circle)
        .overlay {
          if lit {
            let gold = Color(rgb: 0xFFCF58)
            Circle().stroke(gold, lineWidth: 3.5).padding(-6)
              .shadow(color: gold.opacity(0.85), radius: 5)
              .shadow(color: gold.opacity(0.45), radius: 10)
              .allowsHitTesting(false)
          }
        }
        .overlay(alignment: .center) {
          if !label.isEmpty {
            Text(label).font(.system(size: app.large ? 19 : 15, weight: .medium))
              .minimumScaleFactor(0.75)
              .lineLimit(1).frame(width: d * 1.64, height: 22).foregroundStyle(.white).shadow(
                radius: 2
              )
              .offset(y: d / 2 + 17)
          }
        }
        .contentShape(Circle())
    }.accessibilityLabel(actionName)
      .accessibilityValue(lit ? "当前提示的按钮" : "")
      .accessibilityIdentifier(id)
  }
}
struct CameraFeed: View {
  @ObservedObject var preview: Preview
  let effect: Bool
  var body: some View {
    if let frame = preview.frame {
      Image(decorative: frame, scale: 1).resizable().scaledToFill()
        .saturation(effect ? 0.32 : 1).colorMultiply(effect ? Color(rgb: 0xDAF4ED) : .white)
    } else {
      Color.black
    }
  }
}
struct MovementBadge: View {
  @ObservedObject var preview: Preview
  var body: some View {
    Text(preview.movement).font(.headline).padding(10).foregroundStyle(.white).background(
      .black.opacity(0.7), in: Capsule())
  }
}
