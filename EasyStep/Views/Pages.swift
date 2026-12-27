import SwiftUI

extension Color {
  init(rgb: Int) {
    self.init(
      .sRGB, red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
      blue: Double(rgb & 255) / 255)
  }
  static let ink = Color(rgb: 0x153C38), pine = Color(rgb: 0x006B57), paper = Color(rgb: 0xFFFEFA)
  static let mist = Color(rgb: 0xE1F3EA), muted = Color(rgb: 0x526964),
    danger = Color(rgb: 0xAC382E)
}
struct Action: View {
  enum Look { case solid, outlined, soft, plain, danger }
  let title: String
  var style: Look
  var icon: String?
  var run: () -> Void
  init(_ title: String, _ style: Look = .solid, icon: String? = nil, _ run: @escaping () -> Void) {
    self.title = title
    self.style = style
    self.icon = icon
    self.run = run
  }
  var body: some View {
    Button(action: run) {
      HStack {
        Text(title).multilineTextAlignment(.center)
        if let icon { Image(systemName: icon) }
      }
      .font(.headline)
      .padding(9)
      .frame(maxWidth: .infinity, minHeight: style == .plain ? 48 : 58)
      .background(
        style == .solid ? Color.pine : style == .soft ? Color.mist : .clear,
        in: .rect(cornerRadius: 18)
      )
      .overlay {
        if style == .outlined {
          RoundedRectangle(cornerRadius: 18).stroke(Color.pine.opacity(0.56))
        }
      }
      .foregroundStyle(style == .solid ? .white : style == .danger ? Color.danger : Color.pine)
      .contentShape(Rectangle())
    }
  }
}
struct Page<Content: View>: View {
  @ViewBuilder let content: () -> Content
  var body: some View {
    GeometryReader { g in
      ScrollView {
        VStack(alignment: .leading, spacing: 14, content: content)
          .padding(.horizontal, g.size.width < 375 ? 14 : 20)
          .padding(.vertical, 10).frame(minHeight: g.size.height, alignment: .top)
      }.scrollBounceBehavior(.basedOnSize)
    }
  }
}
private struct CardPalette {
  let text: Color
  let accent: Color
  let background: Color
  static let blue = Self(
    text: Color(rgb: 0x163F64), accent: Color(rgb: 0x246395), background: Color(rgb: 0xDDEFFE))
  static let green = Self(text: .ink, accent: .pine, background: Color(rgb: 0xDCF1E6))
  static let orange = Self(
    text: Color(rgb: 0x643718), accent: Color(rgb: 0x90451B), background: Color(rgb: 0xFFEDD2))
  static let coral = Self(
    text: Color(rgb: 0x782D22), accent: Color(rgb: 0xB23F31), background: Color(rgb: 0xFFE4DA))
  static let purple = Self(
    text: Color(rgb: 0x453266), accent: Color(rgb: 0x69499A), background: Color(rgb: 0xEFE8FC))
}

private struct PracticeCard: View {
  let title: String
  let artwork: String
  let palette: CardPalette
  let height: CGFloat
  let action: () -> Void
  @Environment(\.dynamicTypeSize) private var size

  var body: some View {
    let artWidth = min(height, 166)
    Button(action: action) {
      VStack(alignment: .leading, spacing: 10) {
        Text(title).font(.title2.bold()).foregroundStyle(palette.text)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.trailing, size.isAccessibilitySize ? 0 : artWidth * 0.79)
        Image(systemName: "arrow.right").font(.title2.weight(.semibold))
          .foregroundStyle(.white).frame(width: 48, height: 48)
          .background(palette.accent, in: .circle).accessibilityHidden(true)
      }
      .padding(.horizontal, 20).padding(.vertical, 10)
      .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
      .background(alignment: .bottomTrailing) {
        if !size.isAccessibilitySize {
          Image(artwork).resizable().scaledToFit()
            .frame(maxWidth: artWidth, maxHeight: height, alignment: .bottomTrailing)
            .accessibilityHidden(true)
        }
      }
      .background(palette.background)
      .clipShape(.rect(cornerRadius: 26)).contentShape(Rectangle())
    }
    .accessibilityLabel(title)
  }
}

private struct PracticeList<Content: View>: View {
  var title: String
  var root = false
  let count: Int
  @ViewBuilder let content: (CGFloat) -> Content
  @Environment(Practice.self) private var app

  var body: some View {
    GeometryReader { g in
      Page {
        HStack(spacing: 6) {
          if root {
            Image("Brand").resizable().frame(width: 35, height: 35).clipShape(
              .rect(cornerRadius: 11)
            )
            .accessibilityHidden(true)
            Text(TutorOrb.name).font(.system(size: 22, weight: .bold)).tracking(-0.7)
          } else {
            Button {
              app.navigate(.home)
            } label: {
              Label("首页", systemImage: "chevron.left").font(.headline).frame(minHeight: 48)
            }.foregroundStyle(Color.pine).accessibilityIdentifier("homeBack")
          }
          Spacer(minLength: 0)
          Button {
            app.show(.settings)
          } label: {
            Label("设置", systemImage: "slider.horizontal.3").font(.headline)
              .frame(minWidth: 48, minHeight: 48).contentShape(Rectangle())
          }.foregroundStyle(Color.muted)
        }
        Text(title).font(.largeTitle.bold()).padding(.top, g.size.height > 720 ? 22 : 5)
          .padding(.bottom, 6).accessibilityAddTraits(.isHeader).accessibilityIdentifier(
            "homeTitle")
        content(max(110, min(count == 4 ? 160 : 186, (g.size.height - 226) / CGFloat(count))))
      }
    }
  }
}

struct Home: View {
  @Environment(Practice.self) private var app
  var body: some View {
    PracticeList(title: "今天想学什么？", root: true, count: 3) { height in
      PracticeCard(title: "学会视频通话", artwork: "StartCall", palette: .blue, height: height) {
        app.navigate(.videoLessons)
      }.accessibilityIdentifier("videoLessons")
      PracticeCard(title: "学会付款", artwork: "ScanPay", palette: .green, height: height) {
        app.navigate(.paymentLessons)
      }.accessibilityIdentifier("paymentLessons")
      PracticeCard(title: PacketLesson.title, artwork: "SendPacket", palette: .coral, height: height) {
        app.startPacket()
      }.accessibilityIdentifier("sendPacket")
    }
  }
}

struct VideoLessons: View {
  @Environment(Practice.self) private var app
  var body: some View {
    PracticeList(title: "学会视频通话", count: Topic.allCases.count) { height in
      ForEach(Topic.allCases, id: \.self) { topic in
        let style = style(for: topic)
        PracticeCard(title: style.title, artwork: style.art, palette: style.palette, height: height)
        {
          app.choose(topic)
        }.accessibilityIdentifier(topic.rawValue)
      }
    }
  }

  private func style(for topic: Topic) -> (title: String, art: String, palette: CardPalette) {
    switch topic {
    case .dial: (topic.name, "StartCall", .blue)
    case .flip: ("给家人看花", "Flowers", .green)
    case .recover: ("重新打开画面", "Restore", .orange)
    case .free: (topic.name, "FreePractice", .purple)
    }
  }
}

struct PaymentLessons: View {
  @Environment(Practice.self) private var app
  var body: some View {
    PracticeList(title: "学会付款", count: 2) { height in
      PracticeCard(
        title: PaymentLesson.Kind.scan.rawValue, artwork: "ScanPay", palette: .green, height: height
      ) {
        app.startPayment(.scan)
      }.accessibilityIdentifier("scanPay")
      PracticeCard(
        title: PaymentLesson.Kind.code.rawValue, artwork: "ShowCode", palette: .orange,
        height: height
      ) {
        app.startPayment(.code)
      }.accessibilityIdentifier("codePay")
    }
  }
}

struct ResultPage: View {
  @Environment(Practice.self) private var app
  private var title: String {
    switch app.route {
    case .packet: PacketLesson.title
    case .payment: app.payment.kind.rawValue
    default: app.lesson.topic.name
    }
  }
  var body: some View {
    let completed = app.route == .payment || app.route == .packet || app.lesson.completed
    Page {
      HStack {
        Button {
          app.navigate(.home)
        } label: {
          Label("首页", systemImage: "house").frame(minHeight: 48)
        }
        Spacer()
        Text(title).foregroundStyle(Color.ink)
      }.font(.headline).foregroundStyle(Color.pine)
      Spacer()
      VStack(spacing: 12) {
        if completed {
          Image("Medal").resizable().scaledToFit().frame(height: 126).accessibilityHidden(true)
        } else {
          Image(systemName: "phone.down.fill").font(.largeTitle)
        }
        Text(completed ? "已完成" : app.lesson.resultTitle).font(.title.bold())
          .accessibilityIdentifier("outcome")
          .accessibilityActions {
            if app.voice.phase == .speaking {
              Button("停止朗读") { app.invalidate() }
            }
          }
      }.frame(maxWidth: .infinity, minHeight: 228).background(
        Color.mist, in: .rect(cornerRadius: 26))
      Spacer()
      Action("再来一次", completed ? .outlined : .solid) {
        switch app.route {
        case .packet: app.startPacket()
        case .payment: app.startPayment(app.payment.kind)
        default: app.choose(app.lesson.topic)
        }
      }
      Action("返回首页", .soft) { app.navigate(.home) }
    }
  }
}
