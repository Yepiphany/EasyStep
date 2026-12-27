import SwiftUI

@main struct EasyStepApp: App {
  @State private var app = Practice()
  @Environment(\.scenePhase) private var scene
  var body: some Scene {
    WindowGroup {
      Root(app: app)
        .preferredColorScheme(.light)
        .environment(\.locale, Locale(identifier: "zh_CN"))
        .onChange(of: scene) { _, value in
          if value == .background { app.background() }
        }
    }
  }
}

struct Root: View {
  let app: Practice
  @Environment(\.dynamicTypeSize) private var systemSize
  @Environment(\.scenePhase) private var scene
  @Environment(\.accessibilityReduceMotion) private var reduced
  private var slideDuration: Double { reduced ? 0 : 0.34 }
  var body: some View {
    ZStack {
      Color.paper.ignoresSafeArea()
      ZStack {
        switch app.route {
        case .home: Home()
        case .videoLessons: VideoLessons()
        case .paymentLessons: PaymentLessons()
        case .payment: PaymentPractice()
        case .packet: PacketPractice()
        case .weChat: WeChatPractice()
        case .result: ResultPage()
        case .call: EmptyView()
        case .callEnded:
          WeChatPractice(callDuration: app.callDuration(compact: true))
            .transition(.asymmetric(insertion: .identity, removal: .opacity))
            .zIndex(1)
            .task(id: scene) {
              guard scene == .active else { return }
              // Let the call slide away, then leave the duration visible for 1.5 seconds.
              try? await Task.sleep(for: .seconds(slideDuration + 1.5))
              guard !Task.isCancelled else { return }
              app.showResult()
            }
        }
        // The dismissal distance includes the status bar and home indicator.
        ZStack {
          if app.route == .call {
            CallPage().geometryGroup().transition(.move(edge: .top))
          }
        }
        .ignoresSafeArea()
        .zIndex(2)
      }
      .animation(
        reduced ? nil : .easeInOut(duration: app.route == .callEnded ? slideDuration : 0.2),
        value: app.route == .callEnded)
      .overlayPreferenceValue(TutorArea.self) { area in
        if let area {
          GeometryReader { geometry in
            TutorOrb(size: geometry.size, area: geometry[area])
          }
          .ignoresSafeArea()
          .opacity(app.panel?.coversCamera == true ? 0 : 1)
        }
      }
      .allowsHitTesting(app.panel == nil)
      .accessibilityHidden(app.panel != nil)
      if let panel = app.panel {
        Color.black.opacity(panel.coversCamera ? 0.84 : 0.38).ignoresSafeArea()
          .onTapGesture { if !app.busy && !panel.coversCamera { app.dismiss() } }
        PanelView(panel: panel)
          .id(panel)
          .frame(maxHeight: .infinity, alignment: .bottom)
          .accessibilityAddTraits(.isModal)
      }
      if !app.notice.isEmpty {
        Text(app.notice).padding(14).foregroundStyle(.white).background(
          Color.ink, in: .rect(cornerRadius: 16)
        )
        .padding().frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false)
        .accessibilityIdentifier("topNotice")
      }
    }
    .font(.system(.body, design: .default))
    .foregroundStyle(Color.ink)
    .tint(Color.pine)
    .buttonStyle(.plain)
    .dynamicTypeSize(max(systemSize, app.large ? .accessibility2 : .xLarge))
    .statusBarHidden(app.route == .call)
    .environment(app)
  }
}
