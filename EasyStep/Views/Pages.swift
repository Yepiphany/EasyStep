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
struct RowAction: View {
  let title: String
  let icon: String
  var challenge = false
  let run: () -> Void
  init(_ title: String, _ icon: String, challenge: Bool = false, _ run: @escaping () -> Void) {
    self.title = title
    self.icon = icon
    self.challenge = challenge
    self.run = run
  }
  var body: some View {
    Button(action: run) {
      HStack(spacing: 12) {
        Image(systemName: icon).font(.title3).foregroundStyle(
          challenge ? Color(rgb: 0x765798) : .pine
        )
        .frame(width: 44, height: 44).background(
          challenge ? Color(rgb: 0xF1EBFA) : .mist, in: .circle)
        Text(title).font(.headline).multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        Image(systemName: "chevron.right").font(.body.bold()).foregroundStyle(Color.muted)
      }
      .padding(.horizontal, 14).padding(.vertical, 12)
      .frame(minHeight: challenge ? 82 : 74)
      .background(.white, in: .rect(cornerRadius: 20))
      .overlay { RoundedRectangle(cornerRadius: 20).stroke(Color(rgb: 0xBED5CA)) }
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
private struct PracticeCard: View {
  let topic: Topic
  let height: CGFloat
  @Environment(\.dynamicTypeSize) private var size
  @Environment(Practice.self) private var app

  private var style: (title: String, artwork: String, text: Color, accent: Color, background: Color)
  {
    switch topic {
    case .flip:
      ("给家人看花", "Flowers", .ink, .pine, Color(rgb: 0xDCF1E6))
    case .recover:
      ("重新打开画面", "Restore", Color(rgb: 0x643718), Color(rgb: 0x90451B), Color(rgb: 0xFFEDD2))
    case .free:
      (topic.name, "FreePractice", Color(rgb: 0x453266), Color(rgb: 0x69499A), Color(rgb: 0xEFE8FC))
    }
  }

  var body: some View {
    Button {
      app.choose(topic)
    } label: {
      VStack(alignment: .leading, spacing: 14) {
        Text(style.title).font(.title2.bold()).foregroundStyle(style.text)
        Image(systemName: "arrow.right").font(.title2.weight(.semibold))
          .foregroundStyle(.white).frame(width: 48, height: 48)
          .background(style.accent, in: .circle).accessibilityHidden(true)
      }
      .padding(.horizontal, 20).padding(.vertical, 12)
      .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
      .background(alignment: .bottomTrailing) {
        if !size.isAccessibilitySize {
          Image(style.artwork).resizable().scaledToFit()
            .frame(maxWidth: height, maxHeight: height, alignment: .bottomTrailing)
            .accessibilityHidden(true)
        }
      }
      .background(style.background)
      .clipShape(.rect(cornerRadius: 26)).contentShape(Rectangle())
    }
    .accessibilityIdentifier(topic.rawValue)
  }
}

struct Home: View {
  @Environment(Practice.self) private var app
  var body: some View {
    GeometryReader { g in
      Page {
        HStack(spacing: 6) {
          Image("Brand").resizable().frame(width: 35, height: 35).clipShape(.rect(cornerRadius: 11))
            .accessibilityHidden(true)
          Text("EasyStep").font(.system(size: 22, weight: .bold)).tracking(-0.7)
          Spacer(minLength: 0)
        }
        Text("模拟视频通话").font(.largeTitle.bold()).padding(.top, g.size.height > 720 ? 22 : 5).padding(
          .bottom, 6
        )
        .accessibilityIdentifier("homeTitle")
        ForEach(Topic.allCases, id: \.self) { topic in
          PracticeCard(topic: topic, height: max(120, min(192, (g.size.height - 270) / 3)))
        }
        Spacer(minLength: 0)
        HStack {
          Button {
            app.navigate(.history)
          } label: {
            Label("我的练习", systemImage: "clock.arrow.circlepath").frame(minHeight: 48).contentShape(
              Rectangle())
          }
          Spacer()
          Button {
            app.show(.settings)
          } label: {
            Label("设置", systemImage: "slider.horizontal.3").frame(minHeight: 48).contentShape(
              Rectangle())
          }.foregroundStyle(Color.muted)
        }.font(.headline).foregroundStyle(Color.pine)
      }
    }
  }
}

struct ResultPage: View {
  @Environment(Practice.self) private var app
  var body: some View {
    let a = app.lesson
    Page {
      HStack {
        Button {
          app.navigate(.home)
        } label: {
          Label("首页", systemImage: "house").frame(minHeight: 48)
        }
        Spacer()
        Text(a.topic.name).foregroundStyle(Color.ink)
        Spacer()
        Button("记录 ›") { app.navigate(.history) }.frame(minWidth: 50, minHeight: 48)
      }.font(.headline).foregroundStyle(Color.pine)
      Spacer()
      VStack(spacing: 12) {
        if a.end == .done {
          Image("Medal").resizable().scaledToFit().frame(height: 126).accessibilityHidden(true)
        } else {
          Image(systemName: "phone.down.fill").font(.largeTitle)
        }
        Text(a.resultTitle).font(.title.bold()).accessibilityIdentifier("outcome")
          .accessibilityActions {
            if app.voice.phase == .speaking {
              Button("停止朗读") { app.voice.stop() }
            }
          }
      }.frame(maxWidth: .infinity, minHeight: 228).background(
        Color.mist, in: .rect(cornerRadius: 26))
      if app.history.failed { Text("本次记录未保存").foregroundStyle(Color.danger) }
      Spacer()
      Action("再练一次", a.end == .done ? .outlined : .solid) {
        app.choose(a.topic, challenge: a.challenge)
      }
      Action("返回首页", .soft) { app.navigate(.home) }
    }
  }
}

struct HistoryPage: View {
  @Environment(Practice.self) private var app
  var body: some View {
    let list = app.history.history
    let score = ProgressSummary(list)
    Page {
      HStack {
        Button("‹ 首页") { app.navigate(.home) }.foregroundStyle(Color.pine).frame(
          minWidth: 48, minHeight: 48)
        Spacer()
        Text("我的练习")
        Spacer()
        Button("清空") { app.show(.clear) }.foregroundStyle(Color.danger).frame(
          minWidth: 48, minHeight: 48
        ).disabled(list.isEmpty)
      }.font(.headline).frame(minHeight: 48)
      if app.history.failed { Text("记录未保存").foregroundStyle(Color.danger) }
      RowAction("独立挑战", "flag", challenge: true) { app.show(.challenge) }
      if list.isEmpty {
        Spacer()
        VStack(spacing: 18) {
          Image(systemName: "clock.arrow.circlepath").font(.largeTitle)
          Text("还没有记录").font(.title2.bold())
        }.frame(maxWidth: .infinity)
        Action("去练一次") { app.navigate(.home) }
        Spacer()
      } else {
        VStack(alignment: .leading, spacing: 8) {
          Text("独立恢复次数").font(.title3.bold())
          Text(score.total).font(.title.bold())
          if score.valid.isEmpty { Text("仅统计用本机镜头完成或尝试的恢复挑战。").foregroundStyle(Color.muted) }
          DisclosureGroup("查看统计") {
            Text("只统计本机镜头的恢复挑战。\n独立完成次数 / 总次数\n首次　\(score.first)\n重复　\(score.repeated)").frame(
              maxWidth: .infinity, alignment: .leading)
          }.padding(.vertical, 8)
        }.padding(18).background(Color.mist, in: .rect(cornerRadius: 22))
        LazyVStack(alignment: .leading, spacing: 12) {
          ForEach(list) { entry in
            HStack {
              Text(entry.topic.name).font(.headline)
              Spacer()
              Text(entry.result).font(.subheadline.bold()).foregroundStyle(Color.pine)
                .padding(.horizontal, 12).padding(.vertical, 6).background(
                  Color.mist, in: Capsule())
            }
            HStack(alignment: .top) {
              DisclosureGroup {
                Text(
                  entry.source + " · " + entry.mode
                    + (entry.external ? " · 有人帮忙" : "")
                )
                .frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Color.muted)
              } label: {
                Text(entry.date, format: .dateTime.month(.twoDigits).day().hour().minute()).frame(
                  minHeight: 44)
              }
              Button {
                app.choose(entry.topic, challenge: entry.challenge)
              } label: {
                Label("再练一次", systemImage: "arrow.counterclockwise").frame(minHeight: 44)
              }.font(.headline).foregroundStyle(Color.pine)
            }
            Divider()
          }
        }.padding(.top, 16)
      }
    }
  }
}
