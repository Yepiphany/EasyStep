import SwiftUI

// The tutor is drawn with vector shapes. Coordinates use a 100 × 100 artboard.
struct TutorFace: View {
  var body: some View {
    Canvas { ctx, size in
      ctx.scaleBy(x: size.width / 100, y: size.height / 100)
      func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ rgb: Int) {
        ctx.fill(
          Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)), with: .color(Color(rgb: rgb)))
      }
      let hair = 0x243E40
      oval(0, 0, 100, 100, 0xB9E8DD)
      oval(61, 5, 26, 26, hair)
      oval(14, 14, 73, 72, hair)
      oval(20, 80, 60, 48, 0x007B65)
      oval(42, 71, 16, 18, 0xEBA577)
      oval(16, 49, 69, 16, 0xF3B284)
      oval(22, 21, 56, 58, 0xFFDBAD)
      var fringe = Path()
      fringe.move(to: .init(x: 20, y: 50))
      fringe.addQuadCurve(to: .init(x: 55, y: 30), control: .init(x: 44, y: 47))
      fringe.addQuadCurve(to: .init(x: 80, y: 48), control: .init(x: 66, y: 48))
      fringe.addCurve(
        to: .init(x: 20, y: 50), control1: .init(x: 80, y: 1), control2: .init(x: 19, y: 1))
      ctx.fill(fringe, with: .color(Color(rgb: hair)))
      for x in [39.0, 61.0] {
        oval(x - 3, 48, 6, 8, hair)
        oval(x - 1.5, 49, 2, 2, 0xFFFFFF)
      }
      oval(26, 57, 11, 6, 0xFA9A7B)
      oval(63, 57, 11, 6, 0xFA9A7B)
      var smile = Path()
      smile.move(to: .init(x: 44, y: 63))
      smile.addQuadCurve(to: .init(x: 56, y: 63), control: .init(x: 50, y: 71))
      ctx.stroke(
        smile, with: .color(Color(rgb: 0x9D4935)), style: .init(lineWidth: 3, lineCap: .round))
      for k in 0..<5 {
        let a = Double(k) * Double.pi * 0.4
        oval(66 + 7 * cos(a), 23 + 7 * sin(a), 9, 9, 0xFFF6DF)
      }
      oval(66, 23, 9, 9, 0xFFB22E)
    }.clipShape(Circle())
  }
}

struct TutorOrb: View {
  let width, minY, maxY: CGFloat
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
        ? "EasyStep 陪练，轻点选问题，长按提问" : "EasyStep 陪练，轻点重听，长按提问"
    }
  }
  func bounded(_ p: CGPoint) -> CGPoint {
    .init(
      x: min(width - radius - 9, max(radius + 9, p.x)),
      y: min(maxY - radius, max(minY + radius, p.y)))
  }
  private var point: CGPoint { bounded(app.orbPosition ?? .init(x: radius + 22, y: minY + radius)) }
  var body: some View {
    TutorFace().padding(5).background(.white, in: .circle)
      .frame(width: diameter, height: diameter)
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
