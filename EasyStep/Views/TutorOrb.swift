import SwiftUI

struct TutorOrb: View {
  static let name = "小栗"
  static let title = "语音助手\(name)"

  let width, minY, maxY, captionBottom: CGFloat
  @Environment(Practice.self) private var app
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var origin: CGPoint?
  @State private var timer: Task<Void, Never>?
  @State private var dragged = false
  @State private var held = false
  @State private var downAt = Date.distantFuture
  @State private var pulse = false
  private var diameter: CGFloat { app.large ? 76 : max(60, min(width * 0.167, 78)) }
  private var radius: CGFloat { diameter / 2 }
  private var phase: OrbPhase { app.voice.phase }
  private var feedback: String {
    #if DEBUG
      if !app.testIntent.isEmpty { return app.testIntent }
    #endif
    return app.hint?.line ?? ""
  }
  private var ring: Color {
    switch phase {
    case .listening: Color(rgb: 0x25E879)
    case .speaking: Color(rgb: 0x359DFF)
    case .preparing, .transcribing, .waiting: .white
    case .idle: .clear
    }
  }
  private var label: String {
    switch phase {
    case .preparing: "准备提问，轻点取消"
    case .listening: "正在听，轻点取消"
    case .transcribing: "正在转成文字，轻点取消"
    case .waiting: "等待回答，轻点取消"
    case .speaking: "正在播放，轻点重听"
    case .idle:
      app.lesson.topic == .free && app.hint == nil
        ? "\(Self.title)，轻点选问题，长按提问" : "\(Self.title)，轻点重听，长按提问"
    }
  }
  func bounded(_ p: CGPoint) -> CGPoint {
    .init(
      x: min(width - radius - 9, max(radius + 9, p.x)),
      y: min(maxY - radius, max(minY + radius, p.y)))
  }
  private var point: CGPoint { bounded(app.orbPosition ?? .init(x: radius + 22, y: minY + radius)) }
  // Keep captions inside the space to the left of the picture-in-picture feed.
  private var caption: some View {
    let left: CGFloat = 14
    let right = width * 0.73 - 12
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
    return SpeechCaption(text: app.voice.caption, speaking: phase == .speaking)
      .frame(width: max(0, end - x), height: max(0, bottom - top), alignment: above ? .bottom : .top)
      .offset(x: x, y: top)
  }

  var body: some View {
    if !app.voice.caption.isEmpty { caption }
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
        DragGesture(minimumDistance: 0, coordinateSpace: .global).onChanged { value in
          if origin == nil {
            origin = point
            downAt = value.time
            held = false
            dragged = false
            timer = Task { @MainActor in
              do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
              guard !dragged, origin != nil else { return }
              held = true
              app.longPress()
            }
          }
          let t = value.translation
          if !held && (dragged || hypot(t.width, t.height) > 8), let start = origin {
            timer?.cancel()
            dragged = true
            app.orbPosition = bounded(.init(x: start.x + t.width, y: start.y + t.height))
          }
        }.onEnded { value in
          timer?.cancel()
          // A busy run loop may deliver the touch-up event before the 650 ms task resumes.
          if !held && !dragged && origin != nil {
            if value.time.timeIntervalSince(downAt) >= 0.65 {
              app.longPress()
            } else {
              app.tapOrb()
            }
          }
          origin = nil
        }
      )
      .accessibilityElement(children: .ignore)
      .accessibilityIdentifier("tutor")
      .accessibilityLabel(label)
      .accessibilityValue(feedback)
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { app.tapOrb() }
      .accessibilityAction(named: "提问") { app.longPress() }
      .accessibilityAction(named: "点选帮助") { app.show(.help) }
      .onAppear {
        if !reduced {
          withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            pulse = true
          }
        }
      }
      .onDisappear {
        timer?.cancel()
        origin = nil
      }
      .position(point)
  }
}

private struct SpeechCaption: View {
  let text: String
  let speaking: Bool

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
      Label(speaking ? TutorOrb.name : "您", systemImage: speaking ? "waveform" : "mic.fill")
        .font(.subheadline.bold())
        .foregroundStyle(Color(rgb: speaking ? 0x9CD4FF : 0x8DF2BF))
        .fixedSize()
      ViewThatFits(in: .vertical) {
        message
        ScrollView {
          message
        }
        .defaultScrollAnchor(speaking ? .top : .bottom)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    .foregroundStyle(.white)
    .padding(.vertical, 11).padding(.horizontal, 13)
    .background(Color(rgb: 0x102329).opacity(0.91), in: .rect(cornerRadius: 18))
  }
}
