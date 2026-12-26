import SwiftUI

struct PaymentCodePage: View {
  @Environment(Practice.self) private var app
  private var hidden: Bool { app.payment.step == .warning }
  private var processing: Bool { app.payment.step == .processing }
  private let green = Color(rgb: 0x2AAD6B)
  private let secondary = Color(rgb: 0x576B95)
  private let services = [
    ("yensign.circle", "二维码收款"), ("envelope", "面对面红包"),
    ("arrow.left.arrow.right", "向银行卡或手机号转账"), ("hand.thumbsup", "赞赏码"),
    ("list.clipboard", "群收款"),
  ]

  var body: some View {
    GeometryReader { g in
      let width = g.size.width
      VStack(spacing: 0) {
        PaymentHeader(title: "收付款").foregroundStyle(.white)
        ScrollViewReader { scroll in
          ScrollView {
            VStack(spacing: 8) {
              VStack(spacing: 0) {
                HStack(spacing: 10) {
                  Image(systemName: "checkmark.rectangle").foregroundStyle(Color.wePay)
                    .font(.system(size: 22)).accessibilityHidden(true)
                  Text("付款码")
                  Spacer()
                  Button {
                    app.redirect(from: "付款码更多选项")
                  } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Color.gray)
                      .frame(width: 46, height: 46).contentShape(Rectangle())
                  }.accessibilityLabel("付款码更多选项")
                }.padding(.leading, 17).padding(.trailing, 9).frame(height: 63)
                ZStack {
                  codeBody(width: width)
                    .blur(radius: hidden ? 16 : 0)
                    .allowsHitTesting(!hidden)
                    .accessibilityHidden(hidden)
                  if hidden { safetyNotice }
                }
              }
              .background(.white).clipShape(.rect(cornerRadius: 9))
              serviceList
              HStack(spacing: 16) {
                footerLink("收付款页管理")
                footerLink("添加到桌面")
              }.padding(.top, 6).padding(.bottom, 30)
            }.padding(8).id("codeTop")
          }
          .accessibilityIdentifier("walletScroll")
          .onChange(of: hidden) { _, concealed in
            if !concealed { scroll.scrollTo("codeTop", anchor: .top) }
          }
        }
        if !hidden {
          Button {
            app.payStep(.present)
          } label: {
            HStack(spacing: 9) {
              if processing {
                ProgressView().tint(.pine)
              } else {
                Image(systemName: "barcode.viewfinder")
              }
              Text(processing ? "模拟支付中" : "模拟商家扫码").fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity, minHeight: 51)
            .foregroundStyle(Color.pine)
            .background(Color.white, in: .rect(cornerRadius: 10))
            .overlay { DialHighlight(radius: 12).padding(-2) }
          }
          .accessibilityIdentifier("merchantScan")
          .padding(.horizontal, 20).padding(.vertical, 10)
        }
      }
      .allowsHitTesting(!processing)
      .background(green.ignoresSafeArea())
    }
  }

  private var safetyNotice: some View {
    VStack(spacing: 0) {
      Spacer()
      Image(systemName: "checkmark.shield").font(.system(size: 46)).foregroundStyle(.gray)
        .accessibilityHidden(true)
      Text("该功能用于向商家付款时出示使用，请不要将付款码及数字发送给他人。")
        .multilineTextAlignment(.center).lineSpacing(4).padding(.horizontal, 23)
        .fixedSize(horizontal: false, vertical: true).padding(.top, 28)
      Spacer()
      Button {
        app.payStep(.acknowledge)
      } label: {
        Text("我知道了").fontWeight(.medium).foregroundStyle(.white)
          .frame(width: 185, height: 49).background(Color.wePay, in: .rect(cornerRadius: 7))
          .overlay { DialHighlight(radius: 9).padding(-3) }
      }.accessibilityIdentifier("acknowledgeCode")
      Spacer().frame(height: 41)
      Button {
        app.redirect(from: "使用说明")
      } label: {
        Text("使用说明").font(.system(size: app.large ? 18 : 14))
          .foregroundStyle(secondary).frame(minHeight: 44).contentShape(Rectangle())
      }.padding(.bottom, 10)
    }
    .frame(maxWidth: .infinity)
    .background(Color(white: 0.975).opacity(0.81))
  }

  private func codeBody(width: CGFloat) -> some View {
    VStack(spacing: 0) {
      Divider()
      Text("模拟付款码").font(.system(size: app.large ? 17 : 14))
        .foregroundStyle(Color(white: 0.46)).padding(.top, 18).padding(.bottom, 11)
      PracticeBarcode().frame(height: width * 0.25).padding(.horizontal, 8)
      PracticeCode().frame(width: width * 0.365, height: width * 0.365)
        .padding(.top, 27).padding(.bottom, 30)
      WalletRow(preferred: true)
    }.padding(.horizontal, 16).padding(.bottom, 16)
  }

  private var serviceList: some View {
    VStack(spacing: 0) {
      ForEach(services, id: \.1) { symbol, title in
        Button {
          app.redirect(from: title)
        } label: {
          HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 20)).frame(width: 23)
            Text(title)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 14)).opacity(0.4)
          }.padding(.horizontal, 17).frame(maxWidth: .infinity, minHeight: 67)
            .contentShape(Rectangle())
        }.accessibilityLabel(title)
        if title != "群收款" {
          Color.white.opacity(0.14).frame(height: 0.7).padding(.leading, 49)
        }
      }
    }.foregroundStyle(Color.white).background(
      Color.white.opacity(0.065), in: .rect(cornerRadius: 9))
  }

  private func footerLink(_ text: String) -> some View {
    Button {
      app.redirect(from: text)
    } label: {
      HStack(spacing: 4) {
        Text(text)
        Image(systemName: "chevron.right").font(.system(size: 11)).opacity(0.45)
      }.font(.system(size: app.large ? 17 : 14)).foregroundStyle(.white)
        .frame(minHeight: 44).contentShape(Rectangle())
    }.accessibilityLabel(text)
  }
}

/// Just alternating strokes for a simulated checkout, unrelated to any payment number.
private struct PracticeBarcode: View {
  var body: some View {
    Canvas { context, size in
      let widths = [
        2, 1, 1, 2, 3, 1, 1, 2, 1, 1, 2, 2, 3, 1, 1, 2, 2, 1, 1, 1, 3, 2, 1, 1, 2, 1, 2, 2, 1, 2, 3,
        1,
        2, 1, 1, 2, 1, 2, 2, 1, 3, 2, 1, 1, 2, 1, 1, 2, 1, 2, 3, 1, 1, 2, 2, 1, 2, 1, 1, 1, 3, 2, 1,
        2, 2, 1,
        1, 2, 1, 2, 3, 1, 1, 2, 1, 1, 2, 2, 3, 1, 1, 1, 2, 1, 1, 2, 1, 2, 2, 1, 3, 1, 1, 2, 1, 1, 2,
      ]
      let unit = size.width / CGFloat(widths.reduce(0, +))
      var x: CGFloat = 0
      var path = Path()
      for (i, value) in widths.enumerated() {
        let w = CGFloat(value) * unit
        if i.isMultiple(of: 2) {
          path.addRect(CGRect(x: x, y: 0, width: w, height: size.height))
        }
        x += w
      }
      context.fill(path, with: .color(.black), style: FillStyle(antialiased: false))
    }.accessibilityHidden(true)
  }
}
