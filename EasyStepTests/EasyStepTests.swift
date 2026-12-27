import XCTest

@MainActor final class EasyStepTests: XCTestCase {
  let app = XCUIApplication()
  private let openingLabel = "小栗正在准备练习介绍，轻点语音提问"
  private let guidanceLabel = "正在生成引导，轻点语音提问"
  private let silenceReply = "没听清您说的话，请再点一下小栗头像。"
  override func setUp() {
    super.setUp()
    continueAfterFailure = false
    app.launchArguments = ["-isolated", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
    if ProcessInfo.processInfo.environment["EASYSTEP_CHECK_ONLINE"] == "1"
      && name.contains("testOnline")
    {
      app.launchArguments.append("-liveModel")
      app.launchEnvironment["EASYSTEP_TEST_QUESTION"] = "我的画面怎么黑了？"
    }
    if name.contains("testPrivacyAndFallback") {
      app.launchEnvironment["EASYSTEP_TEST_TRANSCRIPT"] = "保持关闭"
    } else if name.contains("testPrivateInputBlocked") {
      app.launchEnvironment["EASYSTEP_TEST_TRANSCRIPT"] = "0000-0000"
    } else if name.contains("testOfflineQuestion") {
      app.launchArguments.append("-offlineQuestion")
    } else if name.contains("testSpeechSilenceSingleCaption") {
      app.launchEnvironment["EASYSTEP_TEST_FEEDBACK"] = silenceReply
    }
    let fixtures = [
      "testPrivacyAndFallback": "voiceManual", "testPrivateInputBlocked": "voiceManual",
      "testTimeoutAndStaleAnswer": "voiceManual", "testBackgroundAndCancel": "voiceManual",
      "testWeChatTutorQuestion": "voiceManual", "testOfflineQuestion": "voiceManual",
      "testCameraDenied": "denied", "testCameraRollback": "cameraLost",
      "testListeningPause": "voiceSample", "testListeningSurvives": "voiceManual",
      "testManualFinish": "voiceManual", "testVoiceTimeout": "voiceSample",
      "testRecordingLimit": "voiceManual", "testPaymentCode": "voiceManual", "testPacket": "voiceManual",
      "testWeChatTutorContinuity": "voiceSilence", "testOnlineVoice": "voiceSample",
      "testSpeechSilence": "voiceSilence", "testGuided": "voiceSilence",
      "testFreePractice": "voiceSilence", "testNoHelpMenu": "voiceSilence",
    ]
    // Isolated tests must not open the host microphone when tapping the avatar.
    app.launchEnvironment["EASYSTEP_FIXTURE"] =
      fixtures.first(where: { name.contains($0.key) })?.value ?? "voiceUnavailable"
    app.launch()
    if !name.contains("testPayment") && !name.contains("testPacket") { tap("videoLessons") }
  }
  func control(_ s: String) -> XCUIElement {
    let button = app.buttons[s].firstMatch
    XCTAssertTrue(button.exists || button.waitForExistence(timeout: 5), "Missing \(s)")
    return button
  }
  func tap(_ s: String) { control(s).tap() }
  func picture(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
  func wait(_ seconds: Double = 0.52) async throws { try await Task.sleep(for: .seconds(seconds)) }
  private func assertQuietPractice() {
    let tutor = control("tutor")
    XCTAssertEqual(tutor.label, "语音助手小栗，轻点语音提问，拖动换位置")
    XCTAssertTrue((tutor.value as? String ?? "").isEmpty)
    for key in ["video", "flip", "mic", "hang"] {
      XCTAssertNotEqual(control(key).value as? String, "当前提示的按钮")
    }
  }
  private func expandChatTools() {
    tap("chatPlus")
    XCTAssertTrue(control("chatVideo").wait(for: \.isHittable, toEqual: true, timeout: 3))
  }
  private func openCallMenu() {
    tap("chatVideo")
    // The last row enters the screen after the video button.
    XCTAssertTrue(control("cancelCall").wait(for: \.isHittable, toEqual: true, timeout: 3))
  }
  private func dialDaughter() {
    tap("daughter")
    expandChatTools()
    openCallMenu()
    tap("confirmVideo")
  }

  private func hangUpToChat() {
    tap("hang")
    let duration = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '通话时长'")).firstMatch
    XCTAssertTrue(duration.exists || duration.waitForExistence(timeout: 1))
    XCTAssertNotNil(duration.label.range(of: #"通话时长 (\d+:)?\d{2}:\d{2}"#, options: .regularExpression))
    XCTAssertTrue(app.scrollViews["chatHistory"].exists)
    XCTAssertFalse(app.staticTexts["outcome"].exists)
    XCTAssertFalse(app.buttons["tutor"].exists)
    XCTAssertFalse(app.buttons["confirmVideo"].exists)
    XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 4))
    XCTAssertFalse(duration.exists)
  }

  private func assertCallOptionsVisible() {
    let screen = app.windows.firstMatch.frame
    let video = control("confirmVideo")
    let audio = control("audioCall")
    let cancel = control("cancelCall")
    for button in [video, audio, cancel] {
      XCTAssertTrue(button.isHittable, button.label)
      XCTAssertTrue(screen.contains(button.frame), button.label)
      XCTAssertEqual(button.frame.width, screen.width, accuracy: 1)
      XCTAssertGreaterThanOrEqual(button.frame.height, 48)
    }
    XCTAssertLessThanOrEqual(video.frame.maxY, audio.frame.minY + 1)
    XCTAssertLessThan(audio.frame.maxY, cancel.frame.minY)
    XCTAssertEqual(video.frame.height, audio.frame.height, accuracy: 1)
    XCTAssertLessThan(control("tutor").frame.maxY, video.frame.minY)
  }

  private func startPacket() {
    tap("sendPacket")
    XCTAssertEqual(control("tutor").label, openingLabel)
    XCTAssertTrue(app.staticTexts["微信"].exists)
    XCTAssertTrue(control("daughter").isHittable)
    XCTAssertFalse(app.buttons["chatPlus"].exists)
  }

  private func openPacketForm() {
    tap("daughter")
    expandChatTools()
    tap("chatPacket")
    XCTAssertTrue(control("packetAmount").wait(for: \.isHittable, toEqual: true, timeout: 3))
  }

  private func expectPacket(_ message: String) async throws {
    let card = app.descendants(matching: .any)["sentPacket"].firstMatch
    XCTAssertTrue(card.waitForExistence(timeout: 4))
    XCTAssertEqual(card.label, "我，红包，" + message)
    XCTAssertTrue(app.scrollViews["chatHistory"].exists)
    XCTAssertFalse(app.staticTexts["outcome"].exists)
    XCTAssertFalse(app.buttons["tutor"].exists)
    picture(message == "你好" ? "红包发送后" : "大字红包发送后")
    XCTAssertTrue(app.buttons["chatPacket"].waitForNonExistence(timeout: 3))
    try await wait(0.4)
    XCTAssertTrue(card.exists)
    XCTAssertLessThanOrEqual(card.frame.maxY, control("chatPlus").frame.minY)
    picture(message == "你好" ? "聊天红包" : "大字聊天红包")
    assertCompleted()
    XCTAssertFalse(card.exists)
  }

  func testPacketFromInbox() async throws {
    let entry = control("sendPacket")
    XCTAssertEqual(entry.label, "学会发红包")
    XCTAssertGreaterThan(entry.frame.minY, control("paymentLessons").frame.maxY)
    picture("三项学习")
    startPacket()
    picture("红包微信首页")
    tap("微信加号")
    XCTAssertTrue(control("daughter").isHittable)
    tap("daughter")
    XCTAssertTrue(control("chatPlus").isHittable)
    picture("红包聊天")
    tap("chatBack")
    XCTAssertTrue(control("daughter").isHittable)
    tap("daughter")
    expandChatTools()
    tap("chatPlus")
    try await wait()
    XCTAssertFalse(app.buttons["chatPacket"].exists)
    expandChatTools()
    picture("红包菜单")
    tap("chatVideo")
    XCTAssertFalse(app.buttons["confirmVideo"].exists)
    tap("chatPacket")
    try await wait()
    XCTAssertFalse(control("packMoney").isEnabled)
    picture("红包表单")
    tap("packetAmount")
    try await wait()
    XCTAssertEqual(control("pay").label, "确定")
    for key in ["0", ".", "0", "0"] { tap("key-" + key) }
    XCTAssertFalse(control("packMoney").isEnabled)
    for _ in 0..<4 { tap("key-delete") }
    for key in ["1", "0", "0"] { tap("key-" + key) }
    XCTAssertEqual(app.staticTexts["packetTotal"].label, "100.00")
    picture("红包金额")
    tap("pay")
    try await wait()
    let field = app.textFields["packetGreeting"]
    field.tap()
    try await wait()
    field.typeText("你好")
    picture("编辑祝福语")
    field.typeText("\n")
    try await wait()
    tap("packMoney")
    try await wait()
    XCTAssertTrue(app.staticTexts["微信红包"].exists)
    XCTAssertTrue(app.staticTexts["¥ 100.00"].exists)
    picture("红包确认")
    tap("closePayment")
    try await wait()
    XCTAssertEqual(field.value as? String, "你好")
    XCTAssertEqual(app.staticTexts["packetTotal"].label, "100.00")
    tap("packMoney")
    try await wait()
    tap("confirmPay")
    try await wait(0.8)
    picture("模拟支付反馈")
    try await expectPacket("你好")
    tap("再来一次")
    XCTAssertTrue(control("daughter").isHittable)
    XCTAssertFalse(app.buttons["chatPlus"].exists)
    openPacketForm()
    XCTAssertFalse(control("packMoney").isEnabled)
    XCTAssertEqual(app.staticTexts["packetTotal"].label, "0.00")
    tap("packetBack")
    XCTAssertTrue(control("chatPacket").isHittable)
    tap("chatBack")
    tap("chatBack")
    XCTAssertTrue(control("sendPacket").isHittable)
  }

  func testPacketAmountLimit() async throws {
    startPacket()
    openPacketForm()
    func openKeypad() async throws {
      tap("packetAmount")
      try await wait()
      XCTAssertTrue(control("key-delete").isHittable)
    }
    try await openKeypad()
    for digit in ["5", "0", "0"] { tap("key-" + digit) }
    let warning = app.staticTexts["packetLimit"]
    let pack = control("packMoney")
    let total = app.staticTexts["packetTotal"]
    XCTAssertEqual(warning.label, "单个红包金额不可超过200元")
    XCTAssertEqual(total.label, "500.00")
    XCTAssertTrue(control("key-delete").isHittable)
    picture("红包金额超限")
    func assertDismissed() async throws {
      XCTAssertTrue(app.buttons["key-delete"].waitForNonExistence(timeout: 2))
      try await wait()
      XCTAssertTrue(warning.exists)
      XCTAssertFalse(app.buttons["confirmPay"].exists)
      XCTAssertEqual(total.label, "500.00")
      XCTAssertEqual(control("tutor").label, "语音助手小栗，轻点语音提问，拖动换位置")
    }
    pack.tap()
    try await assertDismissed()
    picture("红包超限收起键盘")
    pack.tap()
    try await assertDismissed()
    try await openKeypad()
    app.coordinate(withNormalizedOffset: .zero)
      .withOffset(CGVector(dx: app.frame.width * 0.9, dy: total.frame.midY)).tap()
    try await assertDismissed()
    try await openKeypad()
    tap("pay")
    try await assertDismissed()
    let greeting = app.textFields["packetGreeting"]
    greeting.tap()
    try await wait()
    greeting.typeText("你好")
    pack.tap()
    try await assertDismissed()
    XCTAssertFalse(app.keyboards.firstMatch.exists)
    XCTAssertEqual(greeting.value as? String, "你好")
    try await openKeypad()
    for _ in 0..<3 { tap("key-delete") }
    for digit in ["2", "0", "0", ".", "0", "1"] { tap("key-" + digit) }
    XCTAssertEqual(total.label, "200.01")
    XCTAssertTrue(warning.exists)
    tap("key-delete")
    tap("key-0")
    XCTAssertEqual(total.label, "200.00")
    XCTAssertFalse(warning.exists)
    XCTAssertTrue(pack.isEnabled)
    tap("pay")
    try await wait()
    tap("packMoney")
    XCTAssertTrue(control("confirmPay").wait(for: \.isHittable, toEqual: true, timeout: 3))
    XCTAssertTrue(app.staticTexts["¥ 200.00"].exists)
  }

  func testPacketDefaultAndLargeText() async throws {
    tap("设置")
    app.switches["放大文字"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    tap("关闭")
    picture("大字三项学习")
    startPacket()
    openPacketForm()
    try await wait()
    tap("tutor")
    XCTAssertTrue(control("说完了").isHittable)
    tap("取消")
    tap("packetAmount")
    try await wait()
    tap("key-5")
    picture("大字红包金额")
    tap("pay")
    try await wait()
    tap("packetCover")
    tap("花开")
    try await wait()
    XCTAssertEqual(control("packetCover").value as? String, "花开")
    picture("大字红包表单")
    tap("packMoney")
    try await wait()
    picture("大字红包确认")
    tap("confirmPay")
    try await expectPacket("恭喜发财，大吉大利")
    tap("返回首页")
    XCTAssertTrue(control("sendPacket").isHittable)
  }

  func testPaymentScan() async throws {
    XCTAssertEqual(control("videoLessons").label, "学会视频通话")
    XCTAssertFalse(app.buttons["T0"].exists)
    picture("学习首页")
    tap("videoLessons")
    picture("通话列表")
    tap("homeBack")
    XCTAssertEqual(control("paymentLessons").label, "学会付款")
    tap("paymentLessons")
    picture("付款列表")
    XCTAssertEqual(control("scanPay").label, "扫码付款")
    tap("scanPay")
    XCTAssertEqual(control("tutor").label, openingLabel)
    picture("付款微信")
    tap("微信加号")
    picture("扫码菜单")
    tap("收付款")
    XCTAssertTrue(control("扫一扫").isHittable)
    tap("扫一扫")
    picture("模拟扫码")
    XCTAssertFalse(control("pay").isEnabled)
    XCTAssertTrue(app.staticTexts["海阔天空（**山）"].exists)
    for digit in ["0", ".", "0", "0"] { tap("key-" + digit) }
    XCTAssertFalse(control("pay").isEnabled)
    for _ in 0..<4 { tap("key-delete") }
    tap("key-1")
    tap("key-0")
    XCTAssertTrue(control("pay").isEnabled)
    XCTAssertEqual(app.staticTexts["amountValue"].label, "10")
    picture("付款金额")
    tap("pay")
    try await wait()
    XCTAssertTrue(app.staticTexts["付款给海阔天空（**山）"].exists)
    XCTAssertTrue(app.staticTexts["¥ 10.00"].exists)
    tap("closePayment")
    try await wait()
    XCTAssertEqual(app.staticTexts["amountValue"].label, "10")
    tap("pay")
    try await wait()
    picture("核对付款")
    tap("confirmPay")
    XCTAssertTrue(control("完成").isHittable)
    XCTAssertTrue(app.staticTexts["模拟支付成功"].exists)
    XCTAssertTrue(app.staticTexts["海阔天空（**山）"].exists)
    XCTAssertTrue(app.staticTexts["¥ 10.00"].exists)
    picture("付款成功")
    tap("完成")
    XCTAssertTrue(app.staticTexts["微信"].exists)
    assertCompleted()
    tap("再来一次")
    XCTAssertEqual(control("tutor").label, openingLabel)
    tap("chatBack")
    XCTAssertTrue(control("scanPay").isHittable)
  }

  func testPaymentCode() async throws {
    tap("paymentLessons")
    XCTAssertEqual(control("codePay").label, "使用付款码付款")
    XCTAssertGreaterThan(control("codePay").frame.minY, control("scanPay").frame.maxY)
    picture("两项付款练习")
    tap("codePay")
    XCTAssertEqual(control("tutor").label, openingLabel)
    tap("微信加号")
    picture("收付款菜单")
    tap("扫一扫")
    XCTAssertTrue(control("收付款").isHittable)
    tap("收付款")
    try await wait()
    let acknowledgement = control("acknowledgeCode")
    XCTAssertTrue(acknowledgement.isHittable)
    XCTAssertFalse(app.buttons["merchantScan"].exists)
    XCTAssertFalse(app.staticTexts["模拟付款码"].exists)
    picture("付款码安全提醒")
    tap("tutor")
    XCTAssertTrue(control("说完了").isHittable)
    tap("取消")
    tap("payBack")
    tap("微信加号")
    tap("收付款")
    try await wait()
    tap("acknowledgeCode")
    try await wait()
    XCTAssertTrue(app.staticTexts["模拟付款码"].exists)
    XCTAssertTrue(app.staticTexts["零钱"].exists)
    XCTAssertFalse(app.buttons["pay"].exists)
    picture("出示付款码")
    let wallet = app.scrollViews["walletScroll"]
    wallet.swipeUp()
    XCTAssertTrue(control("群收款").isHittable)
    XCTAssertTrue(control("收付款页管理").isHittable)
    picture("收付款下半页")
    XCTAssertFalse(app.buttons["merchantScan"].exists)
    XCTAssertTrue(app.staticTexts["生活超市"].waitForExistence(timeout: 6))
    XCTAssertFalse(app.staticTexts["商家已扫码"].exists)
    XCTAssertFalse(app.images["Payee"].exists)
    XCTAssertTrue(app.staticTexts["¥ 32.5"].exists)
    XCTAssertTrue(control("完成").isHittable)
    tap("完成")
    assertCompleted()
    tap("再来一次")
    tap("微信加号")
    tap("收付款")
    XCTAssertTrue(control("acknowledgeCode").exists)
    XCTAssertFalse(app.buttons["merchantScan"].exists)
  }

  func testPaymentLargeText() async throws {
    tap("设置")
    let large = app.switches["放大文字"].firstMatch
    large.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    tap("关闭")
    picture("大字学习首页")
    tap("paymentLessons")
    picture("大字付款列表")
    tap("codePay")
    tap("微信加号")
    tap("收付款")
    try await wait()
    picture("大字安全提醒")
    XCTAssertTrue(control("acknowledgeCode").isHittable)
    tap("acknowledgeCode")
    try await wait()
    picture("大字出示付款码")
    tap("payBack")
    tap("chatBack")
    tap("scanPay")
    tap("微信加号")
    tap("扫一扫")
    tap("key-2")
    picture("大字付款金额")
    tap("pay")
    try await wait()
    picture("大字付款确认")
    tap("confirmPay")
    tap("完成")
    assertCompleted()
    tap("返回首页")
    XCTAssertTrue(control("paymentLessons").isHittable)
  }

  func testPracticeEntrances() {
    let entries = ["进入视频通话", "给家人看花", "重新打开画面", "自由练习"]
    var bottom: CGFloat = 0
    for (index, name) in entries.enumerated() {
      let button = control("T" + String(index))
      XCTAssertEqual(button.label, name)
      XCTAssertGreaterThan(button.frame.minY, bottom)
      bottom = button.frame.maxY
    }
    tap("T0")
    XCTAssertEqual(control("tutor").label, openingLabel)
    XCTAssertTrue(control("daughter").isHittable)
    tap("daughter")
    tap("chatBack")
    XCTAssertEqual(control("tutor").label, guidanceLabel)
    tap("chatBack")
    for key in ["T1", "T2"] {
      tap(key)
      XCTAssertEqual(control("tutor").label, openingLabel)
      let camera = control("video")
      XCTAssertTrue(camera.wait(for: \.isHittable, toEqual: true, timeout: 5))
      XCTAssertEqual(camera.label, key == "T1" ? "摄像头已开" : "摄像头已关")
      XCTAssertFalse(app.buttons["daughter"].exists)
      XCTAssertFalse(app.buttons["用样例画面"].exists)
      XCTAssertFalse(app.buttons["finishDial"].exists)
      camera.tap()
      XCTAssertEqual(camera.label, key == "T1" ? "摄像头已关" : "摄像头已开")
      hangUpToChat()
      XCTAssertEqual(app.staticTexts["outcome"].label, "通话已结束")
      tap("返回首页")
      tap("videoLessons")
    }
    tap("T3")
    XCTAssertEqual(control("tutor").label, openingLabel)
    XCTAssertTrue(control("daughter").isHittable)
    XCTAssertFalse(app.buttons["video"].exists)
    tap("daughter")
    tap("chatBack")
    XCTAssertEqual(control("tutor").label, "语音助手小栗，轻点语音提问，拖动换位置")
  }

  func testWeChatDialing() {
    tap("T0")
    XCTAssertTrue(app.staticTexts["微信"].exists)
    XCTAssertEqual(control("daughter").label, "女儿")
    XCTAssertFalse(app.buttons["用样例画面"].exists)
    let tutor = control("tutor")
    func checkStep(_ name: String, _ target: String, opening: Bool = false) {
      XCTAssertTrue(tutor.wait(for: \.label, toEqual: opening ? openingLabel : guidanceLabel, timeout: 3))
      XCTAssertTrue(tutor.isHittable)
      XCTAssertTrue(control(target).isHittable)
      XCTAssertFalse(app.staticTexts["speechCaption"].exists)
      picture(name)
    }
    checkStep("微信列表", "daughter", opening: true)
    tap("daughter")
    checkStep("女儿聊天", "chatPlus")
    let plus = control("chatPlus")
    let restingFrame = plus.frame
    func checkCollapsedChat() {
      XCTAssertTrue(plus.wait(for: \.frame, toEqual: restingFrame, timeout: 3))
      XCTAssertTrue(plus.isHittable)
      XCTAssertEqual(plus.label, "加号")
      XCTAssertFalse(app.buttons["chatVideo"].exists)
      XCTAssertFalse(app.buttons["confirmVideo"].exists)
    }
    tap("chatPlus")
    checkStep("更多功能", "chatVideo")
    XCTAssertLessThan(plus.frame.midY, restingFrame.midY)
    tap("chatTransfer")
    XCTAssertEqual(tutor.label, guidanceLabel)
    tap("chatVideo")
    checkStep("通话选择", "confirmVideo")
    assertCallOptionsVisible()
    tap("audioCall")
    XCTAssertEqual(tutor.label, guidanceLabel)
    tap("cancelCall")
    checkCollapsedChat()
    expandChatTools()
    openCallMenu()
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    checkCollapsedChat()
    expandChatTools()
    tap("chatPlus")
    checkCollapsedChat()
    tap("chatBack")
    XCTAssertTrue(control("daughter").isHittable)
    tap("chatBack")
    tap("T0")
    dialDaughter()
    XCTAssertFalse(app.buttons["finishDial"].exists)
    XCTAssertTrue(control("hang").isHittable)
    XCTAssertFalse(app.buttons["用样例画面"].exists)
    assertGuide(target: "hang")
    picture("已接通")
    tap("mic")
    assertGuide(target: "hang")
    hangUpToChat()
    assertCompleted()
    picture("挂断后完成")
    tap("再来一次")
    XCTAssertEqual(control("tutor").label, openingLabel)
    XCTAssertTrue(control("daughter").isHittable)
    dialDaughter()
    tap("pause")
    tap("继续通话")
    assertGuide(target: "hang")
    hangUpToChat()
    assertCompleted()
  }

  func testWeChatTutorContinuity() {
    tap("T3")
    let tutor = control("tutor")
    let start = tutor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    let initialX = tutor.frame.midX
    start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 60, dy: 25)))
    let moved = tutor.frame
    XCTAssertGreaterThan(moved.midX, initialX + 30)
    tap("daughter")
    tutor.tap()
    let caption = app.staticTexts["speechCaption"].firstMatch
    XCTAssertFalse(caption.exists)
    XCTAssertTrue(control("说完了").isHittable)
    tap("取消")
    XCTAssertFalse(caption.exists)
    expandChatTools()
    openCallMenu()
    tutor.tap()
    XCTAssertTrue(control("说完了").isHittable)
    XCTAssertLessThan(control("说完了").frame.maxY, control("confirmVideo").frame.minY)
    tap("confirmVideo")
    assertQuietPractice()
    XCTAssertFalse(caption.exists)
    XCTAssertFalse(app.buttons["说完了"].exists)
    XCTAssertEqual(tutor.frame.midX, moved.midX, accuracy: 2)
    XCTAssertEqual(tutor.frame.midY, moved.midY, accuracy: 2)
  }
  func testWeChatTutorQuestion() {
    tap("T3")
    tap("daughter")
    sendVoiceQuestion()
    XCTAssertEqual(control("tutor").label, "等待回答，轻点取消")
    tap("chatPlus")
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
  }

  func testFreePractice() async throws {
    let free = control("T3")
    XCTAssertEqual(free.label, "自由练习")
    XCTAssertFalse(app.buttons["我想自己试"].exists)
    XCTAssertFalse(app.buttons["我的练习"].exists)
    XCTAssertFalse(app.buttons["独立挑战"].exists)
    for key in ["T0", "T1", "T2"] {
      let card = control(key)
      XCTAssertEqual(card.frame.width, free.frame.width, accuracy: 1)
      XCTAssertEqual(card.frame.height, free.frame.height, accuracy: 1)
    }
    picture("四项练习")
    free.tap()
    XCTAssertEqual(control("tutor").label, openingLabel)
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
    tap("tutor")
    XCTAssertTrue(control("说完了").isHittable)
    tap("取消")
    dialDaughter()
    assertQuietPractice()
    XCTAssertTrue(control("inset").label.contains("样例画面，前置"))
    picture("自由练习")
    tap("flip")
    XCTAssertTrue(control("inset").label.contains("后置"))
    try await wait()
    tap("flip")
    XCTAssertTrue(control("inset").label.contains("前置"))
    tap("mic")
    assertQuietPractice()
    tap("tutor")
    XCTAssertTrue(control("说完了").isHittable)
    tap("取消")
    tap("video")
    assertQuietPractice()
    tap("tutor")
    XCTAssertTrue(control("说完了").isHittable)
    tap("取消")
    assertQuietPractice()
    tap("pause")
    tap("继续通话")
    assertQuietPractice()
    tap("pause")
    tap("重新开始")
    XCTAssertEqual(control("tutor").label, openingLabel)
    dialDaughter()
    assertQuietPractice()
    hangUpToChat()
    XCTAssertEqual(app.staticTexts["outcome"].label, "通话已结束")
    tap("再来一次")
    XCTAssertEqual(control("tutor").label, openingLabel)
    dialDaughter()
    assertQuietPractice()
    tap("hang")
    tap("返回首页")
    tap("videoLessons")
    tap("T1")
    assertGuide(target: "flip", opening: true)
  }
  func testListeningPauseWaitsForManualSend() async throws {
    tap("T3")
    dialDaughter()
    let tutor = control("tutor")
    tutor.tap()
    XCTAssertTrue(control("说完了").isHittable)
    XCTAssertTrue(app.images["recordingWaveform"].exists)
    XCTAssertFalse(app.staticTexts["正在听"].exists)
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
    try await wait(4)
    XCTAssertEqual(tutor.label, "正在听，轻点取消")
    tap("说完了")
    XCTAssertTrue(tutor.wait(for: \.label, toEqual: "等待回答，轻点取消", timeout: 3))
    XCTAssertFalse(app.images["recordingWaveform"].exists)
    XCTAssertFalse(app.buttons["确认发送"].exists)
    XCTAssertFalse(app.buttons["试听录音"].exists)
    picture("点说完了后等待回答")
    tap("取消")
    assertQuietPractice()
  }
  func testRecordingLimitWaitsForManualSend() {
    tap("T3")
    let tutor = control("tutor")
    tutor.tap()
    XCTAssertTrue(app.staticTexts["录音已停止"].waitForExistence(timeout: 34))
    XCTAssertEqual(tutor.label, "录音已停止，轻点取消")
    XCTAssertTrue(control("取消").isHittable)
    tap("说完了")
    XCTAssertTrue(tutor.wait(for: \.label, toEqual: "等待回答，轻点取消", timeout: 3))
    tap("取消")
  }
  func testListeningSurvivesReleaseAndCancels() async throws {
    tap("T3")
    dialDaughter()
    let tutor = control("tutor")
    let start = tutor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    let y = tutor.frame.midY
    start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 30, dy: 80)))
    XCTAssertGreaterThan(tutor.frame.midY, y + 40)
    assertQuietPractice()
    tutor.tap()
    XCTAssertTrue(tutor.wait(for: \.label, toEqual: "正在听，轻点取消", timeout: 2))
    try await wait(1.9)
    XCTAssertTrue(control("说完了").isHittable)
    picture("轻点后正在听")
    tutor.tap()
    try await wait(4)
    assertQuietPractice()
    XCTAssertFalse(app.buttons["说完了"].exists)
    XCTAssertFalse(app.staticTexts["核对问题"].exists)
  }
  func testManualFinishSendsAndCanCancel() async throws {
    tap("T3")
    tap("tutor")
    XCTAssertTrue(app.images["recordingWaveform"].exists)
    picture("微信列表录音波形")
    tap("说完了")
    XCTAssertTrue(control("tutor").wait(for: \.label, toEqual: "等待回答，轻点取消", timeout: 3))
    tap("取消")
    try await wait(5.5)
    XCTAssertFalse(app.staticTexts["输入问题"].exists)
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
    XCTAssertEqual(control("tutor").label, "语音助手小栗，轻点语音提问，拖动换位置")
  }
  private func assertFeedback(_ keyword: String, timeout: Double = 4) {
    let caption = app.staticTexts["speechCaption"].firstMatch
    XCTAssertTrue(caption.waitForExistence(timeout: timeout))
    XCTAssertTrue(caption.label.contains(keyword), caption.label)
    let tutor = control("tutor")
    XCTAssertEqual(tutor.value as? String, caption.label)
    XCTAssertTrue(tutor.isHittable)
    XCTAssertFalse(app.staticTexts["输入问题"].exists)
    XCTAssertFalse(app.textFields["您的问题"].exists)
    XCTAssertFalse(app.buttons["重新说"].exists)
    XCTAssertFalse(app.buttons["发送"].exists)
    XCTAssertFalse(app.keyboards.firstMatch.exists)
  }
  private func assertConnectionFeedback() {
    assertFeedback("连接异常", timeout: 8)
    let captions = app.staticTexts.matching(identifier: "speechCaption")
    XCTAssertEqual(captions.count, 1)
    XCTAssertTrue(captions.firstMatch.label.contains("继续练习"))
    XCTAssertFalse(app.staticTexts["topNotice"].exists)
  }
  func testVoiceTimeoutAllowsImmediateRetry() {
    tap("T3")
    sendVoiceQuestion()
    assertFeedback("头像", timeout: 9)
    XCTAssertTrue(control("daughter").isHittable)
    picture("小栗在微信列表提示重试")
    tap("tutor")
    XCTAssertTrue(control("说完了").isHittable)
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
    tap("取消")
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
  }
  func testOfflineQuestionKeepsPracticeInteractive() {
    tap("T0")
    sendVoiceQuestion()
    assertFeedback("网络")
    XCTAssertFalse(app.staticTexts["topNotice"].exists)
    tap("daughter")
    XCTAssertTrue(control("chatPlus").isHittable)
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
  }
  func testSpeechSilenceSingleCaption() async throws {
    tap("T3")
    tap("daughter")
    sendVoiceQuestion()
    let caption = app.staticTexts["speechCaption"].firstMatch
    XCTAssertFalse(caption.exists)
    XCTAssertEqual(control("tutor").value as? String, "")
    assertFeedback(silenceReply)
    XCTAssertEqual(caption.label, silenceReply)
    tap("tutor")
    XCTAssertFalse(caption.exists)
    tap("说完了")
    tap("tutor")
    try await wait(2)
    XCTAssertTrue(control("说完了").isHittable)
    XCTAssertFalse(caption.exists)
    tap("取消")
  }
  func testSpeechSilenceDoesNotSubmit() async throws {
    tap("T3")
    dialDaughter()
    sendVoiceQuestion()
    assertFeedback("没听清")
    tap("tutor")
    try await wait(9)
    XCTAssertTrue(control("说完了").isHittable)
    assertFeedback("没听清", timeout: 6)
    tap("tutor")
    tap("取消")
    assertQuietPractice()
  }
  func testVoiceFallbackInFreePractice() {
    tap("T3")
    dialDaughter()
    tap("tutor")
    assertFeedback("麦克风")
    tap("mic")
    assertQuietPractice()
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
  }
  func testOnlyInsetSwapsFeeds() {
    tap("T1")
    let main = app.images["mainFeed"]
    let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
    XCTAssertFalse(app.buttons["mainFeed"].exists)
    XCTAssertEqual(main.label, "女儿的画面")
    center.tap()
    XCTAssertEqual(main.label, "女儿的画面")
    XCTAssertTrue(control("inset").label.contains("前置"))
    picture("女儿主画面")
    tap("inset")
    XCTAssertTrue(main.label.contains("前置"))
    center.tap()
    XCTAssertTrue(main.label.contains("前置"))
    XCTAssertTrue(control("inset").label.contains("女儿的画面"))
    picture("女儿小窗")
    tap("inset")
    XCTAssertEqual(main.label, "女儿的画面")
    tap("video")
    XCTAssertTrue(control("inset").label.contains("画面已关闭"))
    XCTAssertEqual(main.label, "女儿的画面")
  }
  private func assertCompleted() {
    let title = app.staticTexts["outcome"]
    XCTAssertTrue(title.waitForExistence(timeout: 4))
    XCTAssertEqual(title.label, "已完成")
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
    let retry = control("再来一次")
    let home = control("返回首页")
    XCTAssertTrue(retry.isHittable && home.isHittable)
    XCTAssertLessThan(retry.frame.maxY, home.frame.minY)
    for removed in ["记录 ›", "这次有人帮我", "撤销“有人帮忙”", "我想自己试", "练习恢复画面"] {
      XCTAssertFalse(app.buttons[removed].exists, removed)
    }
  }
  func testGuided() async throws {
    _ = control("T1")
    picture("视频通话练习列表")
    tap("T1")
    assertGuide(target: "flip", opening: true)
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
    picture("进入切换练习")
    tap("inset")
    tap("tutor")
    XCTAssertEqual(control("tutor").label, "正在听，轻点取消")
    XCTAssertFalse(app.staticTexts["speechCaption"].firstMatch.exists)
    XCTAssertTrue(control("说完了").isHittable)
    picture("轻点打断引导并提问")
    tap("取消")
    tap("mic")
    tap("speaker")
    tap("effect")
    tap("flip")
    tap("video")
    XCTAssertFalse(control("flip").isEnabled)
    try await wait()
    tap("video")
    XCTAssertTrue(app.images["mainFeed"].label.contains("后置"))
    XCTAssertEqual(control("mic").label, "麦克风已关")
    tap("flip")
    assertCompleted()
    picture("结果")
    tap("再来一次")
    tap("pause")
    tap("继续通话")
    tap("hang")
    XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 4))
    XCTAssertEqual(app.staticTexts["outcome"].label, "通话已结束")
    tap("返回首页")
    tap("videoLessons")
    XCTAssertTrue(control("T1").isHittable)
  }
  private func assertGuide(target: String?, opening: Bool = false) {
    XCTAssertTrue(control("tutor").wait(
      for: \.label, toEqual: opening ? openingLabel : guidanceLabel, timeout: 4))
    for key in ["video", "flip", "mic", "hang"] {
      XCTAssertEqual(control(key).value as? String == "当前提示的按钮", key == target, key)
    }
  }
  func testConnectionFeedbackOncePerOutage() {
    // Simulate the old saved preference via the launch argument defaults domain.
    app.terminate()
    app.launchArguments += ["-read", "NO"]
    app.launch()
    tap("videoLessons")
    _ = control("T1")
    XCTAssertFalse(app.buttons["reading"].exists)
    tap("设置")
    XCTAssertTrue(app.switches["放大文字"].firstMatch.exists)
    XCTAssertTrue(app.staticTexts["语音助手小栗"].exists)
    XCTAssertFalse(app.switches["语音引导"].exists)
    tap("关闭")
    tap("T1")
    XCTAssertFalse(app.switches["lessonReading"].exists)
    assertGuide(target: "flip", opening: true)
    assertConnectionFeedback()
    XCTAssertEqual(control("flip").value as? String, "当前提示的按钮")
    picture("小栗提示连接异常")
    tap("flip")
    assertGuide(target: "flip")
    XCTAssertTrue(control("tutor").wait(for: \.label, toEqual: "语音助手小栗，轻点语音提问，拖动换位置", timeout: 7))
    XCTAssertFalse(app.staticTexts["topNotice"].exists)
    XCTAssertFalse(app.staticTexts["speechCaption"].firstMatch.exists)
    XCTAssertEqual(control("flip").value as? String, "当前提示的按钮")
    tap("pause")
    tap("重新开始")
    assertGuide(target: "flip", opening: true)
    assertConnectionFeedback()
  }
  func testAutomaticRecoveryGuide() {
    tap("T2")
    assertGuide(target: "video", opening: true)
    picture("进入恢复练习")
    tap("video")
    assertGuide(target: "flip")
    tap("flip")
    assertGuide(target: "flip")
    tap("pause")
    tap("继续通话")
    assertGuide(target: "flip")
    tap("flip")
    assertCompleted()
    tap("返回首页")
    tap("videoLessons")
    XCTAssertTrue(control("T3").isHittable)
  }

  private func sendVoiceQuestion() {
    tap("tutor")
    tap("说完了")
  }
  func testPrivacyAndFallback() {
    startRecovery()
    sendVoiceQuestion()
    XCTAssertTrue(control("tutor").wait(for: \.label, toEqual: "等待回答，轻点取消", timeout: 3))
    XCTAssertFalse(app.buttons["保持关闭"].exists)
    XCTAssertFalse(app.buttons["展示东西"].exists)
    tap("pause")
    tap("继续通话")
    assertGuide(target: nil)
    XCTAssertFalse(control("flip").isEnabled)
  }
  func testNoHelpMenuAndTapStartsSpeech() {
    tap("T3")
    dialDaughter()
    tap("pause")
    XCTAssertFalse(app.buttons["点选帮助"].exists)
    tap("继续通话")
    control("tutor").press(forDuration: 0.9)
    assertQuietPractice()
    XCTAssertFalse(app.buttons["说完了"].exists)
    XCTAssertFalse(app.buttons["直接选问题"].exists)
    XCTAssertFalse(app.buttons["自己提问"].exists)
    tap("tutor")
    XCTAssertTrue(control("说完了").waitForExistence(timeout: 3))
    XCTAssertEqual(control("tutor").label, "正在听，轻点取消")
    tap("取消")
    XCTAssertFalse(app.buttons["说完了"].exists)
  }
  func testTimeoutAndStaleAnswer() async throws {
    startRecovery()
    sendVoiceQuestion()
    assertFeedback("连接超时", timeout: 9)
    XCTAssertFalse(control("flip").isEnabled)
    picture("小栗在通话中提示重试")
    sendVoiceQuestion()
    tap("video")
    try await wait(5.5)
    XCTAssertFalse(app.staticTexts["topNotice"].exists)
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
    tap("flip")
    try await wait()
    tap("flip")
    assertCompleted()
  }
  func startRecovery() {
    tap("T2")
    XCTAssertFalse(app.switches["lessonReading"].exists)
  }
  func finishRecovery() async throws {
    tap("video")
    tap("flip")
    try await wait()
    tap("flip")
  }
  func testCameraDenied() {
    tap("T2")
    tap("pause")
    XCTAssertTrue(app.staticTexts["样例画面"].exists)
    tap("用本机镜头")
    XCTAssertTrue(app.staticTexts["相机不可用"].waitForExistence(timeout: 3))
    tap("改用样例")
    XCTAssertFalse(control("flip").isEnabled)
    hangUpToChat()
    XCTAssertEqual(app.staticTexts["outcome"].label, "通话已结束")
  }
  func testCameraRollback() async throws {
    tap("T1")
    tap("pause")
    tap("用本机镜头")
    let flip = control("flip")
    XCTAssertTrue(flip.wait(for: \.isEnabled, toEqual: true, timeout: 4))
    flip.tap()
    XCTAssertFalse(flip.isEnabled)
    let notice = app.staticTexts["topNotice"]
    XCTAssertTrue(notice.waitForExistence(timeout: 4))
    XCTAssertEqual(notice.label, "切换失败，已恢复原来的画面。")
    XCTAssertTrue(control("inset").label.contains("前置"))
    XCTAssertTrue(flip.isEnabled)
    tap("flip")
    XCTAssertTrue(app.staticTexts["镜头暂不可用"].waitForExistence(timeout: 5))
    picture("模拟双镜头失败")
    tap("用样例重新开始")
    XCTAssertTrue(control("inset").label.contains("样例画面，前置"))
    tap("flip")
    try await wait()
    tap("flip")
    assertCompleted()
  }
  func testVoiceFallback() async throws {
    startRecovery()
    tap("tutor")
    assertFeedback("麦克风")
    XCTAssertTrue(control("video").isHittable)
    try await finishRecovery()
    assertCompleted()
  }
  func testBackgroundAndCancel() async throws {
    startRecovery()
    sendVoiceQuestion()
    tap("tutor")
    XCTAssertFalse(control("tutor").label.contains("等待"))
    XCUIDevice.shared.press(.home)
    XCTAssertTrue(
      app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
    app.activate()
    XCTAssertTrue(app.staticTexts["已暂停"].waitForExistence(timeout: 5))
    tap("继续通话")
    assertGuide(target: "video")
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
    assertConnectionFeedback()
    try await finishRecovery()
    assertCompleted()
  }

  func testLargeTextAndTargets() async throws {
    tap("设置")
    let large = app.switches["放大文字"].firstMatch
    large.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    XCTAssertEqual(large.value as? String, "1")
    tap("关闭")
    for key in ["T0", "T1", "T2", "T3", "设置"] {
      let button = control(key)
      XCTAssertGreaterThanOrEqual(button.frame.width, 48, key)
      XCTAssertGreaterThanOrEqual(button.frame.height, 48, key)
    }
    picture("大字视频通话练习列表")
    try app.performAccessibilityAudit(for: [.hitRegion, .textClipped])
    tap("T0")
    tap("daughter")
    expandChatTools()
    picture("大字更多功能")
    openCallMenu()
    assertCallOptionsVisible()
    picture("大字通话选择")
    tap("confirmVideo")
    hangUpToChat()
    tap("返回首页")
    tap("videoLessons")
    tap("T1")
    assertGuide(target: "flip", opening: true)
    for key in ["mic", "speaker", "video", "hang", "effect", "flip", "tutor", "pause"] {
      let b = control(key)
      XCTAssertTrue(b.isHittable, key)
      XCTAssertFalse(b.label.isEmpty, key)
      XCTAssertGreaterThanOrEqual(b.frame.width, 44, key)
      XCTAssertGreaterThanOrEqual(b.frame.height, 44, key)
    }
    picture("大字通话")
    try app.performAccessibilityAudit(for: [.hitRegion, .textClipped])
    tap("flip")
    try await wait(2)
    XCTAssertTrue(control("inset").label.contains("后置"))
    tap("flip")
    assertCompleted()
    picture("大字结果")
    tap("返回首页")
    tap("videoLessons")
    XCTAssertTrue(control("T2").isHittable)
  }

  func testPrivateInputBlocked() {
    startRecovery()
    sendVoiceQuestion()
    assertFeedback("个人信息")
    XCTAssertFalse(app.staticTexts["speechCaption"].firstMatch.label.contains("0000"))
    XCTAssertFalse(control("flip").isEnabled)
  }

  private func expectQwenSpeech() async {
    let tutor = control("tutor")
    let result = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "value BEGINSWITH 'pcm:' AND value != 'pcm:'"), object: tutor)
    let status = await XCTWaiter.fulfillment(of: [result], timeout: 28)
    XCTAssertEqual(status, .completed)
    let caption = app.staticTexts["speechCaption"].firstMatch
    XCTAssertTrue(caption.exists)
    XCTAssertFalse(caption.label.isEmpty)
    XCTAssertFalse(caption.label.hasPrefix("{"))
    let reply = caption.label.lowercased()
    for term in ["千问", "通义", "阿里云", "qwen", "dashscope"] {
      XCTAssertFalse(reply.contains(term))
    }
  }

  func testOnline() async throws {
    try XCTSkipUnless(app.launchArguments.contains("-liveModel"), "需显式启用小栗联调")
    startRecovery()
    await expectQwenSpeech()
    // The first audio can arrive before the rest of the opening transcript.
    let introduction = XCTNSPredicateExpectation(
      predicate: NSPredicate(
        format: "value CONTAINS '小栗' AND value CONTAINS '花' AND value CONTAINS '头像' AND value CONTAINS '绿' AND value CONTAINS '说完了'"),
      object: control("tutor"))
    let status = await XCTWaiter.fulfillment(of: [introduction], timeout: 30)
    XCTAssertEqual(status, .completed)
    // This isolated process simulates an unavailable microphone, so only the issue is sent.
    tap("tutor")
    await expectQwenSpeech()
    let feedback = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "value CONTAINS '麦克风'"), object: control("tutor"))
    let feedbackStatus = await XCTWaiter.fulfillment(of: [feedback], timeout: 10)
    XCTAssertEqual(feedbackStatus, .completed)
    XCTAssertFalse(app.staticTexts["输入问题"].exists)
    XCTAssertFalse(control("flip").isEnabled)
    XCTAssertEqual(control("video").label, "摄像头已关")
    picture("小栗提示检查麦克风")
    tap("video")
    tap("flip")
    try await wait()
    tap("flip")
    assertCompleted()
    picture("在线求助后完成")
  }
  func testOnlineVoice() async throws {
    try XCTSkipUnless(app.launchArguments.contains("-liveModel"), "仅联调时发送临时合成的测试问题")
    startRecovery()
    tap("tutor")
    XCTAssertTrue(app.staticTexts["录音已停止"].waitForExistence(timeout: 12))
    tap("说完了")
    await expectQwenSpeech()
    XCTAssertFalse(control("flip").isEnabled)
    XCTAssertEqual(control("video").label, "摄像头已关")
    picture("小栗音频回答")
  }
}
