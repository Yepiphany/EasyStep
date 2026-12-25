import XCTest

@MainActor final class EasyStepTests: XCTestCase {
  let app = XCUIApplication()
  override func setUp() {
    super.setUp()
    continueAfterFailure = false
    app.launchArguments = ["-isolated", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
    if ProcessInfo.processInfo.environment["EASYSTEP_CHECK_ONLINE"] == "1"
      && name.contains("testOnline")
    {
      app.launchArguments.append("-liveModel")
    }
    let fixtures = [
      "testCameraDenied": "denied", "testCameraRollback": "cameraLost",
      "testVoiceFallback": "voiceUnavailable",
      "testListening": "voiceSample", "testRecognizerError": "voiceFailure",
      "testIncompleteSpeech": "voicePartial", "testCancelledSpeech": "voiceDelayed",
      "testSpeechSilence": "voiceSilence", "testGuided": "voiceSilence",
      "testFreePractice": "voiceSilence",
    ]
    if let test = fixtures.first(where: { name.contains($0.key) }) {
      app.launchEnvironment["EASYSTEP_FIXTURE"] = test.value
    }
    app.launch()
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
    for key in ["video", "flip", "mic"] {
      XCTAssertNotEqual(control(key).value as? String, "当前提示的按钮")
    }
  }
  func testFreePractice() async throws {
    let free = control("T3")
    XCTAssertEqual(free.label, "自由练习")
    XCTAssertFalse(app.buttons["我想自己试"].exists)
    XCTAssertFalse(app.buttons["我的练习"].exists)
    XCTAssertFalse(app.buttons["独立挑战"].exists)
    for key in ["T1", "T2"] {
      let card = control(key)
      XCTAssertEqual(card.frame.width, free.frame.width, accuracy: 1)
      XCTAssertEqual(card.frame.height, free.frame.height, accuracy: 1)
    }
    picture("三项练习")
    free.tap()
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
    openHelp()
    tap("直接选问题")
    tap("静音了吗？")
    assertGuide("麦克风已关，画面不受影响。", target: nil)
    picture("自由练习回答")
    tap("tutor")
    XCTAssertTrue(control("说完了").isHittable)
    tap("取消")
    tap("video")
    assertQuietPractice()
    openHelp()
    tap("告诉我点哪里")
    assertGuide("请点“摄像头已关”。", target: "video")
    tap("video")
    assertQuietPractice()
    tap("pause")
    tap("继续练习")
    assertQuietPractice()
    tap("pause")
    tap("重新开始")
    assertQuietPractice()
    tap("hang")
    tap("再练一次")
    assertQuietPractice()
    tap("hang")
    tap("返回首页")
    tap("T1")
    tap("用样例画面")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
  }
  func testListeningPauseThenReview() async throws {
    tap("T3")
    let tutor = control("tutor")
    tutor.tap()
    let caption = app.staticTexts["speechCaption"].firstMatch
    XCTAssertTrue(caption.waitForExistence(timeout: 8))
    XCTAssertFalse(caption.label.isEmpty)
    XCTAssertEqual(tutor.label, "正在听，轻点取消")
    picture("实时语音输入")
    XCTAssertTrue(app.staticTexts["核对问题"].waitForExistence(timeout: 20))
    picture("停顿后核对语音")
    let question = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS '家人' OR label CONTAINS '右下角'"))
    XCTAssertTrue(question.firstMatch.exists)
    XCTAssertTrue(app.buttons["确认发送"].exists)
    tap("取消")
    assertQuietPractice()
    XCTAssertFalse(caption.exists)
  }
  func testListeningSurvivesReleaseAndCancels() async throws {
    tap("T3")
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
  func testRecognizerErrorAfterFinish() async throws {
    tap("T3")
    tap("tutor")
    try await wait(2.6)
    tap("说完了")
    XCTAssertTrue(app.staticTexts["本机语音识别不可用，请点选或打字。"].waitForExistence(timeout: 5))
    XCTAssertTrue(control("语音提问").isHittable)
    tap("自己提问")
    XCTAssertTrue(app.buttons["核对问题"].exists)
  }
  func testIncompleteSpeechCanBeEdited() async throws {
    tap("T3")
    tap("tutor")
    try await wait(2.6)
    tap("说完了")
    XCTAssertTrue(app.staticTexts["只听清了一部分，请修改或重新说。"].waitForExistence(timeout: 5))
    tap("核对问题")
    XCTAssertTrue(app.staticTexts["怎么切换"].exists)
    XCTAssertTrue(app.buttons["确认发送"].exists)
  }
  func testCancelledSpeechIgnoresLateResult() async throws {
    tap("T3")
    tap("tutor")
    let caption = app.staticTexts["speechCaption"].firstMatch
    XCTAssertTrue(caption.wait(for: \.label, toEqual: "我想", timeout: 2))
    let initialHeight = caption.frame.height
    XCTAssertTrue(caption.wait(for: \.label, toEqual: "我想让家人看看花，应该怎么切换镜头？", timeout: 4))
    XCTAssertGreaterThan(caption.frame.height, initialHeight)
    XCTAssertFalse(caption.frame.intersects(control("inset").frame))
    picture("输入文字自动增高")
    tap("说完了")
    XCTAssertTrue(app.staticTexts["正在转成文字"].waitForExistence(timeout: 1))
    tap("取消")
    try await wait(2.2)
    XCTAssertFalse(caption.exists)
    assertQuietPractice()
    XCTAssertFalse(app.staticTexts["核对问题"].exists)
  }
  func testSpeechSilenceDoesNotSubmit() async throws {
    tap("T3")
    tap("tutor")
    tap("说完了")
    XCTAssertTrue(app.staticTexts["没听清，请再说一次或打字。"].waitForExistence(timeout: 3))
    XCTAssertFalse(app.buttons["确认发送"].exists)
    tap("语音提问")
    try await wait(9)
    XCTAssertTrue(control("说完了").isHittable)
    XCTAssertTrue(app.staticTexts["没听清，请再说一次或打字。"].waitForExistence(timeout: 5))
    tap("语音提问")
    tap("取消")
    assertQuietPractice()
  }
  func testVoiceFallbackInFreePractice() {
    tap("T3")
    tap("tutor")
    XCTAssertTrue(app.staticTexts["本机语音识别不可用，请点选或打字。"].waitForExistence(timeout: 3))
    tap("自己提问")
    tap("我不想让她看见我。")
    XCTAssertTrue(app.staticTexts["自由练习 · 前置画面"].exists)
    tap("在本机回答")
    tap("保持关闭")
    assertGuide("关画面不会挂断。", target: nil)
    tap("video")
    assertQuietPractice()
    openHelp()
    tap("继续自由练习")
    assertQuietPractice()
    XCTAssertFalse(control("flip").isEnabled)
  }
  func testOnlyInsetSwapsFeeds() {
    tap("T1")
    tap("用样例画面")
    let main = app.images["mainFeed"]
    let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
    XCTAssertFalse(app.buttons["mainFeed"].exists)
    XCTAssertEqual(main.label, "模拟对方画面")
    center.tap()
    XCTAssertEqual(main.label, "模拟对方画面")
    XCTAssertTrue(control("inset").label.contains("前置"))
    tap("inset")
    XCTAssertTrue(main.label.contains("前置"))
    center.tap()
    XCTAssertTrue(main.label.contains("前置"))
    XCTAssertTrue(control("inset").label.contains("模拟对方画面"))
    tap("inset")
    XCTAssertEqual(main.label, "模拟对方画面")
  }
  private func assertCompleted() {
    let title = app.staticTexts["outcome"]
    XCTAssertTrue(title.waitForExistence(timeout: 4))
    XCTAssertEqual(title.label, "已完成")
    let retry = control("再练一次")
    let home = control("返回首页")
    XCTAssertTrue(retry.isHittable && home.isHittable)
    XCTAssertLessThan(retry.frame.maxY, home.frame.minY)
    for removed in ["记录 ›", "这次有人帮我", "撤销“有人帮忙”", "我想自己试", "练习恢复画面"] {
      XCTAssertFalse(app.buttons[removed].exists, removed)
    }
  }
  func testGuided() async throws {
    _ = control("T1")
    picture("首页")
    tap("T1")
    tap("用样例画面")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
    XCTAssertEqual(app.staticTexts["speechCaption"].firstMatch.label, "请点右下角的双箭头，给家人看看花。")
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
    tap("再练一次")
    tap("用样例画面")
    tap("pause")
    tap("继续练习")
    tap("hang")
    XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 4))
    XCTAssertEqual(app.staticTexts["outcome"].label, "通话已结束")
    tap("返回首页")
    XCTAssertTrue(control("T1").isHittable)
  }
  private func assertGuide(_ line: String, target: String?) {
    let tutor = control("tutor")
    XCTAssertTrue(tutor.wait(for: \.label, toEqual: "小栗正在说话，轻点语音提问", timeout: 4))
    XCTAssertEqual(tutor.value as? String, line)
    for key in ["video", "flip", "mic"] {
      XCTAssertEqual(control(key).value as? String == "当前提示的按钮", key == target, key)
    }
  }
  func testAlwaysNarratesWithLegacyReadingOff() {
    // Simulate the old saved preference via the launch argument defaults domain.
    app.terminate()
    app.launchArguments += ["-read", "NO"]
    app.launch()
    _ = control("T1")
    XCTAssertFalse(app.buttons["reading"].exists)
    tap("设置")
    XCTAssertTrue(app.switches["放大文字"].firstMatch.exists)
    XCTAssertTrue(app.staticTexts["语音助手小栗"].exists)
    XCTAssertFalse(app.switches["语音引导"].exists)
    tap("关闭")
    tap("T1")
    XCTAssertFalse(app.switches["lessonReading"].exists)
    tap("用样例画面")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
    XCTAssertTrue(app.staticTexts["小栗"].exists)
    XCTAssertTrue(control("tutor").wait(for: \.label, toEqual: "语音助手小栗，轻点语音提问，拖动换位置", timeout: 7))
    XCTAssertFalse(app.staticTexts["speechCaption"].firstMatch.exists)
    tap("pause")
    tap("重新开始")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
  }
  func testAutomaticRecoveryGuide() {
    tap("T2")
    tap("用样例画面")
    assertGuide("请点右边的摄像头，打开画面。", target: "video")
    picture("进入恢复练习")
    tap("video")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
    tap("flip")
    assertGuide("请再点一次右下角的双箭头，切回自己。", target: "flip")
    tap("pause")
    tap("继续练习")
    assertGuide("请再点一次右下角的双箭头，切回自己。", target: "flip")
    tap("flip")
    assertCompleted()
    tap("返回首页")
    XCTAssertTrue(control("T3").isHittable)
  }
  func testPrivacyAndFallback() async throws {
    startRecovery()
    openHelp()
    tap("自己提问")
    tap("我不想让她看见我。")
    tap("在本机回答")
    tap("保持关闭")
    XCTAssertFalse(control("flip").isEnabled)
    tap("pause")
    tap("重新开始")
    openHelp()
    tap("直接选问题")
    tap("静音了吗？")
    tap("pause")
    tap("结束练习")
    tap("结束练习")
    let normalHeight = app.staticTexts["homeTitle"].frame.height
    tap("设置")
    let large = app.switches["放大文字"].firstMatch
    XCTAssertTrue(large.waitForExistence(timeout: 4))
    large.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    XCTAssertEqual(large.value as? String, "1")
    tap("关闭")
    XCTAssertGreaterThan(app.staticTexts["homeTitle"].frame.height, normalHeight)
    picture("放大文字")
    tap("T2")
    tap("用样例画面")
    XCTAssertFalse(control("flip").isEnabled)
  }

  func openHelp() {
    tap("pause")
    tap("点选帮助")
  }
  func submitExample() {
    openHelp()
    tap("自己提问")
    tap("想给家人看花，怎么黑了？")
    picture("核对问题")
    tap("确认发送")
  }
  func testTimeoutAndStaleAnswer() async throws {
    startRecovery()
    submitExample()
    XCTAssertTrue(app.staticTexts["AI 暂不可用，请直接选问题。"].waitForExistence(timeout: 8))
    picture("离线帮助")
    tap("换一种帮助")
    tap("关闭")
    submitExample()
    tap("video")
    try await wait(5.5)
    XCTAssertFalse(app.staticTexts["AI 暂不可用，请直接选问题。"].exists)
    tap("flip")
    try await wait()
    tap("flip")
    assertCompleted()
  }
  func startRecovery() {
    tap("T2")
    XCTAssertFalse(app.switches["lessonReading"].exists)
    tap("用样例画面")
  }
  func finishRecovery() async throws {
    tap("video")
    tap("flip")
    try await wait()
    tap("flip")
  }
  func testCameraDenied() {
    tap("T2")
    let sample = control("用样例画面")
    let camera = control("用本机镜头")
    XCTAssertEqual(sample.frame.size, camera.frame.size)
    XCTAssertLessThan(sample.frame.maxY, camera.frame.minY)
    picture("选择画面")
    camera.tap()
    XCTAssertTrue(app.staticTexts["相机不可用"].waitForExistence(timeout: 3))
    tap("改用样例")
    XCTAssertFalse(control("flip").isEnabled)
    tap("hang")
    XCTAssertEqual(app.staticTexts["outcome"].label, "通话已结束")
  }
  func testCameraRollback() async throws {
    tap("T1")
    tap("用本机镜头")
    let flip = control("flip")
    XCTAssertTrue(flip.wait(for: \.isEnabled, toEqual: true, timeout: 4))
    flip.tap()
    XCTAssertFalse(flip.isEnabled)
    XCTAssertTrue(app.staticTexts["切换失败，已恢复原来的画面。"].waitForExistence(timeout: 4))
    XCTAssertTrue(control("inset").label.contains("前置"))
    XCTAssertTrue(flip.isEnabled)
    tap("flip")
    XCTAssertTrue(app.staticTexts["镜头暂不可用"].waitForExistence(timeout: 5))
    picture("模拟双镜头失败")
    tap("用样例重新练习")
    XCTAssertTrue(control("inset").label.contains("样例画面，前置"))
    tap("flip")
    try await wait()
    tap("flip")
    assertCompleted()
  }
  func testVoiceFallback() async throws {
    startRecovery()
    tap("tutor")
    tap("语音提问")
    XCTAssertTrue(app.staticTexts["本机语音识别不可用，请点选或打字。"].waitForExistence(timeout: 3))
    tap("关闭")
    try await finishRecovery()
    assertCompleted()
  }
  func testBackgroundAndCancel() async throws {
    startRecovery()
    submitExample()
    tap("tutor")
    XCTAssertFalse(control("tutor").label.contains("等待"))
    XCUIDevice.shared.press(.home)
    XCTAssertTrue(
      app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
    app.activate()
    XCTAssertTrue(app.staticTexts["已暂停"].waitForExistence(timeout: 5))
    tap("继续练习")
    try await wait(5.2)
    XCTAssertFalse(app.staticTexts["AI 暂不可用，请直接选问题。"].exists)
    try await finishRecovery()
    assertCompleted()
  }
  func testGradedGuidance() async throws {
    startRecovery()
    for (option, line) in [
      ("刚才怎么了？", "通话还在，打开后先看到自己。"), ("给我提示", "先让画面重新出现。"), ("告诉我点哪里", "请点“摄像头已关”。"),
    ] {
      openHelp()
      tap(option)
      XCTAssertEqual(control("tutor").value as? String, line)
      XCTAssertEqual(control("video").value as? String == "当前提示的按钮", option == "告诉我点哪里")
    }
    tap("pause")
    tap("继续练习")
    try await finishRecovery()
    assertCompleted()
  }
  func testLargeTextAndTargets() async throws {
    tap("设置")
    let large = app.switches["放大文字"].firstMatch
    large.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    XCTAssertEqual(large.value as? String, "1")
    tap("关闭")
    for key in ["T1", "T2", "T3", "设置"] {
      let button = control(key)
      XCTAssertGreaterThanOrEqual(button.frame.width, 48, key)
      XCTAssertGreaterThanOrEqual(button.frame.height, 48, key)
    }
    picture("大字首页")
    try app.performAccessibilityAudit(for: [.hitRegion, .textClipped])
    tap("T1")
    tap("用样例画面")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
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
    XCTAssertTrue(control("T2").isHittable)
  }
  func testOfflineMenu() async throws {
    startRecovery()
    submitExample()
    XCTAssertTrue(app.staticTexts["AI 暂不可用，请直接选问题。"].waitForExistence(timeout: 8))
    tap("给家人看东西")
    XCTAssertEqual(control("tutor").value as? String, "打开后先看到自己。")
    XCTAssertFalse(control("flip").isEnabled)
    try await finishRecovery()
    assertCompleted()
  }
  func testPrivateInputBlocked() {
    startRecovery()
    openHelp()
    tap("自己提问")
    let input = app.textFields["您的问题"].firstMatch
    XCTAssertTrue(input.waitForExistence(timeout: 4))
    input.tap()
    input.typeText("0000-0000")
    tap("核对问题")
    XCTAssertTrue(app.staticTexts["请输入 1–120 字，请勿包含号码、邮箱或密码。"].waitForExistence(timeout: 3))
    XCTAssertFalse(app.buttons["确认发送"].exists)
  }
  func testDismissHelpInLargeText() async throws {
    tap("设置")
    let large = app.switches["放大文字"].firstMatch
    large.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    XCTAssertEqual(large.value as? String, "1")
    tap("关闭")
    startRecovery()
    openHelp()
    XCTAssertTrue(app.staticTexts["语音助手小栗"].exists)
    tap("关闭")
    XCTAssertNotEqual(control("video").value as? String, "当前提示的按钮")
    try await finishRecovery()
    assertCompleted()
  }
  func testOnline() async throws {
    try XCTSkipUnless(app.launchArguments.contains("-liveModel"), "需显式启用同济合成问句联调")
    startRecovery()
    submitExample()
    let hasIntent = NSPredicate(format: "value == %@", "show_item")
    let result = XCTNSPredicateExpectation(
      predicate: hasIntent, object: app.buttons["tutor"].firstMatch)
    let status = await XCTWaiter.fulfillment(of: [result], timeout: 8)
    if app.staticTexts["AI 暂不可用，请直接选问题。"].exists {
      picture("联网回退")
      let reason = app.staticTexts["AI 暂不可用，请直接选问题。"].value as? String ?? "unknown"
      XCTFail("同济在线请求未通过，已确认固定菜单可达。\(reason)")
      return
    }
    XCTAssertEqual(status, .completed)
    XCTAssertFalse(control("flip").isEnabled)
    XCTAssertEqual(control("video").label, "摄像头已关")
    picture("在线回答后画面仍关闭")
    tap("video")
    tap("flip")
    try await wait()
    tap("flip")
    assertCompleted()
    picture("在线求助后完成")
  }
}
