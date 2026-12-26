import SwiftUI

// Each page supplies the space clear of its controls. The same floating tutor spans both pages.
struct TutorArea: PreferenceKey {
  static let defaultValue: Anchor<CGRect>? = nil
  static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
    value = nextValue() ?? value
  }
}

struct TutorOrb: View {
  static let name = "小栗"
  static let title = "语音助手\(name)"

  let size: CGSize
  let area: CGRect
  @Environment(Practice.self) private var app
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var origin: CGPoint?
  @State private var pulse = false
  private var diameter: CGFloat { app.large ? 76 : max(60, min(width * 0.167, 78)) }
  private var radius: CGFloat { diameter / 2 }
  private var phase: OrbPhase { app.voice.phase }
  private var width: CGFloat { size.width }
  private var inCall: Bool { app.route == .call }
  private var controlsY: CGFloat { inCall ? size.height * 0.59 : area.maxY - 44 }
  private var minY: CGFloat { area.minY + (inCall ? 0 : 12) }
  private var maxY: CGFloat {
    phase.showsControls ? controlsY - 44 : area.maxY - (inCall ? 0 : 12)
  }
  private var captionBottom: CGFloat { inCall ? controlsY - 44 : maxY }
  private var feedback: String {
    #if DEBUG
      if DebugFixture.current != nil && app.voice.playedAudio { return "pcm:" + app.lastReply }
    #endif
    return app.lastReply
  }
  private var ring: Color {
    switch phase {
    case .listening: Color(rgb: 0x25E879)
    case .speaking, .feedback: Color(rgb: 0x359DFF)
    case .introducing, .guiding, .preparing, .recorded, .encoding, .waiting: .white
    case .idle: .clear
    }
  }
  private var label: String {
    switch phase {
    case .introducing: "\(Self.name)正在准备练习介绍，轻点语音提问"
    case .guiding: "正在生成引导，轻点语音提问"
    case .preparing: "准备提问，轻点取消"
    case .listening: "正在听，轻点取消"
    case .recorded: "录音已停止，轻点取消"
    case .encoding: "正在准备语音，轻点取消"
    case .waiting: "等待回答，轻点取消"
    case .speaking: "\(Self.name)正在说话，轻点语音提问"
    case .feedback: "\(Self.name)有提示，轻点重新提问"
    case .idle: "\(Self.title)，轻点语音提问，拖动换位置"
    }
  }
  func bounded(_ p: CGPoint) -> CGPoint {
    .init(
      x: min(width - radius - 9, max(radius + 9, p.x)),
      y: min(maxY - radius, max(minY + radius, p.y)))
  }
  private var point: CGPoint {
    // Keep the payment menu and the names of the wallet services readable.
    let onRight = app.route == .payment && (app.payment.step == .code || app.payment.step == .warning
      || app.payment.step == .amount || app.payment.step == .confirm)
    let x = onRight ? width - radius - 19 : radius + 22
    return bounded(app.orbPosition ?? .init(x: x, y: minY + radius))
  }
  // Keep captions inside the space to the left of the picture-in-picture feed.
  private var caption: some View {
    let left: CGFloat = 14
    let right = inCall ? width * 0.73 - 12 : width - 14
    let gap = radius + 16
    let fitsRight = right - point.x - gap >= 140
    let fitsLeft = point.x - gap - left >= 140
    let beside = fitsRight || fitsLeft
    let x = fitsRight ? point.x + gap : left
    let end = !fitsRight && fitsLeft ? point.x - gap : right
    let above = point.y > (minY + captionBottom) / 2
    let inset = beside ? -radius : gap
    let top = above ? minY : max(minY, point.y + inset)
    let bottom = above ? min(captionBottom, point.y - inset) : captionBottom
    return SpeechCaption(text: app.voice.caption)
      .frame(width: max(0, end - x), height: max(0, bottom - top), alignment: above ? .bottom : .top)
      .offset(x: x, y: top)
  }

  var body: some View {
    ZStack(alignment: .topLeading) {
      if app.panel == nil && !app.voice.caption.isEmpty { caption }
      avatar
      if phase.showsControls { controls }
    }
  }

  private var controls: some View {
    HStack(spacing: 12) {
      if phase.canSendRecording {
        if phase == .listening {
          RecordingWaveform(voice: app.voice)
            .frame(width: max(72, min(112, width - 224)), height: 36)
        } else {
          Text("录音已停止").lineLimit(1).minimumScaleFactor(0.8)
        }
        Button("说完了") { app.voice.sendRecording() }
          .padding(.horizontal, 16).frame(minHeight: 48)
          .background(Color.pine, in: Capsule())
          .accessibilityHint("发送这段录音给\(Self.name)")
      } else {
        ProgressView().tint(.white)
        Text(phase == .waiting ? "\(Self.name)正在回答" : "正在处理语音")
      }
      Button("取消") { app.tapOrb() }.frame(minWidth: 50, minHeight: 48)
    }
    .font(.system(size: app.large ? 21 : 18, weight: .semibold))
    .foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 8)
    .background(.black.opacity(0.82), in: Capsule())
    .position(x: width / 2, y: controlsY)
  }

  private var avatar: some View {
    Image("Brand").resizable().scaledToFill()
      .frame(width: diameter, height: diameter)
      .clipShape(Circle())
      .shadow(color: .black.opacity(0.3), radius: 5)
      .overlay {
        Circle().stroke(
          ring, style: StrokeStyle(lineWidth: 3, dash: ring == .white ? [4, 5] : [])
        )
        .padding(reduced || !pulse ? -3 : -7)
        .shadow(color: ring, radius: 5).shadow(color: ring, radius: 9)
      }
      .overlay(alignment: .bottomTrailing) {
        if phase == .listening {
          Image(systemName: "mic.fill").font(.system(size: 15)).foregroundStyle(.white)
            .frame(width: 28, height: 28).background(Color.pine, in: .circle)
        }
      }
      .contentShape(Circle())
      .gesture(
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
          .onChanged { value in
            let start = origin ?? point
            origin = start
            app.orbPosition = bounded(.init(
              x: start.x + value.translation.width, y: start.y + value.translation.height))
          }
          .onEnded { _ in origin = nil }
          .exclusively(before: TapGesture().onEnded { app.tapOrb() })
      )
      .accessibilityElement(children: .ignore)
      .accessibilityIdentifier("tutor")
      .accessibilityLabel(label)
      .accessibilityValue(feedback)
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { app.tapOrb() }
      .onAppear {
        if !reduced {
          withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            pulse = true
          }
        }
      }
      .onDisappear { origin = nil }
      .position(point)
  }
}

private struct RecordingWaveform: View {
  let voice: Voice
  @Environment(\.accessibilityReduceMotion) private var reduced
  private static let peaks: [CGFloat] = [36, 24, 14, 28, 19, 10, 17, 10, 5]

  var body: some View {
    let levels = voice.recordingLevels
    let radius = Self.peaks.count - 1
    HStack(spacing: 3) {
      ForEach(-radius...radius, id: \.self) { index in
        let distance = abs(index)
        let level = distance < levels.count ? CGFloat(levels[distance]) : 0
        let amplitude = 0.32 + 0.68 * level
        Capsule()
          .fill(Color(rgb: 0x72F6BB))
          .frame(height: 4 + (Self.peaks[distance] - 4) * amplitude)
      }
    }
    .animation(reduced ? nil : .easeOut(duration: 0.09), value: levels)
    .accessibilityElement(children: .ignore)
    .accessibilityAddTraits(.isImage)
    .accessibilityLabel("正在录音")
    .accessibilityIdentifier("recordingWaveform")
  }
}

private struct SpeechCaption: View {
  let text: String

  private var message: some View {
    Text(text)
      .font(.body.weight(.medium))
      .lineSpacing(3)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityIdentifier("speechCaption")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      Label(TutorOrb.name, systemImage: "waveform")
        .font(.subheadline.bold())
        .foregroundStyle(Color(rgb: 0x9CD4FF))
        .fixedSize()
      ViewThatFits(in: .vertical) {
        message
        ScrollView {
          message
        }
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    .foregroundStyle(.white)
    .padding(.vertical, 11).padding(.horizontal, 13)
    .background(Color(rgb: 0x102329).opacity(0.91), in: .rect(cornerRadius: 18))
  }
}
