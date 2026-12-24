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
      "testVoiceFallback": "voiceUnavailable", "testSaveFailure": "saveFailure",
      "testStatistics": "statistics",
      "testListening": "voiceSample", "testRecognizerError": "voiceFailure",
      "testIncompleteSpeech": "voicePartial", "testCancelledSpeech": "voiceDelayed",
      "testSpeechSilence": "voiceSilence",
    ]
    if let test = fixtures.first(where: { name.contains($0.key) }) {
      app.launchEnvironment["EASYSTEP_FIXTURE"] = test.value
    }
    if name.contains("testPersistence") || name.contains("testStatistics") {
      app.launchEnvironment["EASYSTEP_TEST_STORE"] = UUID().uuidString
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
    XCTAssertEqual(tutor.label, "EasyStep 陪练，轻点选问题，长按提问")
    XCTAssertTrue((tutor.value as? String ?? "").isEmpty)
    for key in ["video", "flip", "mic"] {
      XCTAssertNotEqual(control(key).value as? String, "当前提示的按钮")
    }
  }
  func testFreePractice() async throws {
    let free = control("T3")
    XCTAssertEqual(free.label, "自由练习")
    XCTAssertFalse(app.buttons["我想自己试"].exists)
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
    tap("tutor")
    tap("直接选问题")
    tap("静音了吗？")
    assertGuide("麦克风已关，画面不受影响。", target: nil)
    picture("自由练习回答")
    tap("tutor")
    assertGuide("麦克风已关，画面不受影响。", target: nil)
    tap("video")
    assertQuietPractice()
    tap("tutor")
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
    tap("记录 ›")
    XCTAssertTrue(app.staticTexts["自由练习"].firstMatch.exists)
    XCTAssertTrue(app.staticTexts["暂无记录"].exists)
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
    tutor.press(forDuration: 1.05)
    // The fixture starts the clip 2.5 seconds into capture, then feeds silence.
    try await wait(3.6)
    XCTAssertEqual(tutor.label, "正在听，轻点取消")
    XCTAssertTrue(app.staticTexts["核对问题"].waitForExistence(timeout: 20))
    picture("停顿后核对语音")
    let question = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS '家人' OR label CONTAINS '右下角'"))
    XCTAssertTrue(question.firstMatch.exists)
    XCTAssertTrue(app.buttons["确认发送"].exists)
    tap("取消")
    assertQuietPractice()
  }
  func testListeningSurvivesReleaseAndCancels() async throws {
    tap("T3")
    let tutor = control("tutor")
    tutor.press(forDuration: 1.05)
    XCTAssertTrue(tutor.wait(for: \.label, toEqual: "正在听，轻点取消", timeout: 2))
    try await wait(1.9)
    XCTAssertTrue(control("说完了").isHittable)
    picture("松手后正在听")
    tutor.tap()
    try await wait(4)
    assertQuietPractice()
    XCTAssertFalse(app.buttons["说完了"].exists)
    XCTAssertFalse(app.staticTexts["核对问题"].exists)
  }
  func testRecognizerErrorAfterFinish() async throws {
    tap("T3")
    control("tutor").press(forDuration: 1.05)
    try await wait(2.6)
    tap("说完了")
    XCTAssertTrue(app.staticTexts["本机语音识别不可用，请点选或打字。"].waitForExistence(timeout: 5))
    XCTAssertTrue(control("语音提问").isHittable)
    tap("自己提问")
    XCTAssertTrue(app.buttons["核对问题"].exists)
  }
  func testIncompleteSpeechCanBeEdited() async throws {
    tap("T3")
    control("tutor").press(forDuration: 1.05)
    try await wait(2.6)
    tap("说完了")
    XCTAssertTrue(app.staticTexts["只听清了一部分，请修改或重新说。"].waitForExistence(timeout: 5))
    tap("核对问题")
    XCTAssertTrue(app.staticTexts["怎么切换"].exists)
    XCTAssertTrue(app.buttons["确认发送"].exists)
  }
  func testCancelledSpeechIgnoresLateResult() async throws {
    tap("T3")
    control("tutor").press(forDuration: 1.05)
    try await wait(2.6)
    tap("说完了")
    XCTAssertTrue(app.staticTexts["正在转成文字"].waitForExistence(timeout: 1))
    tap("取消")
    try await wait(2.2)
    assertQuietPractice()
    XCTAssertFalse(app.staticTexts["核对问题"].exists)
  }
  func testSpeechSilenceDoesNotSubmit() async throws {
    tap("T3")
    control("tutor").press(forDuration: 1.05)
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
    control("tutor").press(forDuration: 1.05)
    XCTAssertTrue(app.staticTexts["本机语音识别不可用，请点选或打字。"].waitForExistence(timeout: 3))
    tap("自己提问")
    tap("我不想让她看见我。")
    XCTAssertTrue(app.staticTexts["自由练习 · 前置画面"].exists)
    tap("在本机回答")
    tap("保持关闭")
    assertGuide("关画面不会挂断。", target: nil)
    tap("video")
    assertQuietPractice()
    tap("tutor")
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
    for removed in ["这次有人帮我", "撤销“有人帮忙”", "我想自己试", "练习恢复画面"] {
      XCTAssertFalse(app.buttons[removed].exists, removed)
    }
  }
  private func checkHistory(_ result: String) {
    XCTAssertEqual(app.staticTexts["outcome"].label, "已完成")
    tap("记录 ›")
    XCTAssertTrue(app.staticTexts[result].waitForExistence(timeout: 4), result)
  }
  func testGuided() async throws {
    _ = control("T1")
    picture("首页")
    tap("T1")
    tap("用样例画面")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
    picture("进入切换练习")
    tap("inset")
    tap("tutor")
    try await wait(0.25)
    picture("语音引导")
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
    XCTAssertTrue(tutor.wait(for: \.label, toEqual: "正在播放，轻点重听", timeout: 4))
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
    XCTAssertFalse(app.switches["语音引导"].exists)
    tap("关闭")
    tap("T1")
    XCTAssertFalse(app.switches["lessonReading"].exists)
    tap("用样例画面")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
    XCTAssertTrue(control("tutor").wait(for: \.label, toEqual: "EasyStep 陪练，轻点重听，长按提问", timeout: 7))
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
  func testIndependentAndAssisted() async throws {
    startRecovery()
    assertGuide("请自己恢复画面，给家人看杯子，再切回自己。", target: nil)
    XCTAssertFalse(control("flip").isEnabled)
    tap("tutor")
    tap("video")
    tap("flip")
    try await wait()
    tap("flip")
    assertCompleted()
    tap("再练一次")
    tap("用样例画面")
    control("tutor").press(forDuration: 1.05)
    tap("告诉我点哪里")
    picture("定位")
    tap("pause")
    tap("继续练习")
    tap("video")
    tap("flip")
    try await wait()
    tap("flip")
    checkHistory("辅助完成")
    XCTAssertTrue(app.staticTexts["独立恢复"].exists)
    picture("我的练习")
    tap("清空")
    tap("保留记录")
    tap("清空")
    tap("确认清空")
    XCTAssertTrue(app.staticTexts["还没有记录"].waitForExistence(timeout: 3))
  }
  func testPrivacyAndFallback() async throws {
    startRecovery()
    control("tutor").press(forDuration: 0.9)
    tap("自己提问")
    tap("我不想让她看见我。")
    tap("在本机回答")
    tap("保持关闭")
    XCTAssertFalse(control("flip").isEnabled)
    tap("pause")
    tap("重新开始")
    control("tutor").press(forDuration: 0.9)
    tap("直接选问题")
    tap("静音了吗？")
    tap("pause")
    tap("结束练习")
    tap("换个目标")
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

  func submitExample() {
    control("tutor").press(forDuration: 1.05)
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
    checkHistory("独立恢复")
  }
  func testPersistence() {
    tap("T1")
    tap("用样例画面")
    tap("hang")
    tap("再练一次")
    tap("用样例画面")
    _ = control("pause")
    app.terminate()
    app.launch()
    tap("我的练习")
    XCTAssertTrue(app.staticTexts["系统中断"].waitForExistence(timeout: 4))
    XCTAssertTrue(app.staticTexts["已挂断"].exists)
    tap("清空")
    tap("确认清空")
    XCTAssertTrue(app.staticTexts["还没有记录"].waitForExistence(timeout: 4))
    app.terminate()
    app.launch()
    tap("我的练习")
    XCTAssertTrue(app.staticTexts["还没有记录"].waitForExistence(timeout: 4))
  }
  func startRecovery() {
    tap("我的练习")
    tap("独立挑战")
    tap("恢复画面")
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
    tap("记录 ›")
    XCTAssertEqual(app.staticTexts.matching(identifier: "已挂断").count, 1)
    XCTAssertFalse(app.staticTexts["设备受限"].exists)
    XCTAssertTrue(app.staticTexts["暂无记录"].exists)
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
    tap("记录 ›")
    XCTAssertEqual(app.staticTexts.matching(identifier: "设备受限").count, 1)
    XCTAssertEqual(app.staticTexts.matching(identifier: "辅助完成").count, 1)
  }
  func testVoiceFallback() async throws {
    startRecovery()
    control("tutor").press(forDuration: 1.05)
    tap("语音提问")
    XCTAssertTrue(app.staticTexts["本机语音识别不可用，请点选或打字。"].waitForExistence(timeout: 3))
    tap("关闭")
    try await finishRecovery()
    checkHistory("独立恢复")
  }
  func testSaveFailure() async throws {
    startRecovery()
    try await finishRecovery()
    XCTAssertEqual(app.staticTexts["outcome"].label, "已完成")
    XCTAssertTrue(app.staticTexts["本次记录未保存"].exists)
    tap("记录 ›")
    XCTAssertTrue(app.staticTexts["记录未保存"].exists)
    XCTAssertTrue(app.staticTexts["还没有记录"].exists)
  }
  func testStatistics() async throws {
    _ = control("我的练习")
    app.terminate()
    app.launchEnvironment.removeValue(forKey: "EASYSTEP_FIXTURE")
    app.launch()
    tap("我的练习")
    XCTAssertTrue(app.staticTexts["2 / 5"].exists)
    tap("查看统计")
    let details = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "1 / 4"))
      .firstMatch
    XCTAssertTrue(details.exists)
    XCTAssertTrue(details.label.contains("1 / 1"))
    try await wait()
    picture("合成统计重启后")
    tap("清空")
    tap("保留记录")
    XCTAssertTrue(app.staticTexts["2 / 5"].exists)
    tap("清空")
    tap("确认清空")
    app.terminate()
    app.launch()
    tap("我的练习")
    XCTAssertTrue(app.staticTexts["还没有记录"].exists)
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
    checkHistory("独立恢复")
  }
  func testGradedGuidance() async throws {
    startRecovery()
    for (option, line) in [
      ("刚才怎么了？", "通话还在，打开后先看到自己。"), ("给我提示", "先让画面重新出现。"), ("告诉我点哪里", "请点“摄像头已关”。"),
    ] {
      tap("pause")
      tap("点选帮助")
      tap(option)
      XCTAssertEqual(control("tutor").value as? String, line)
      XCTAssertEqual(control("video").value as? String == "当前提示的按钮", option == "告诉我点哪里")
    }
    tap("pause")
    tap("继续练习")
    try await finishRecovery()
    checkHistory("辅助完成")
  }
  func testLargeTextAndTargets() async throws {
    tap("设置")
    let large = app.switches["放大文字"].firstMatch
    large.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    XCTAssertEqual(large.value as? String, "1")
    tap("关闭")
    for key in ["T1", "T2", "T3", "我的练习", "设置"] {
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
  func testOfflineMenuCredit() async throws {
    startRecovery()
    submitExample()
    XCTAssertTrue(app.staticTexts["AI 暂不可用，请直接选问题。"].waitForExistence(timeout: 8))
    tap("给家人看东西")
    XCTAssertEqual(control("tutor").value as? String, "打开后先看到自己。")
    XCTAssertFalse(control("flip").isEnabled)
    try await finishRecovery()
    checkHistory("辅助完成")
  }
  func testPrivateInputBlocked() {
    startRecovery()
    tap("pause")
    tap("点选帮助")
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
    tap("tutor")
    control("tutor").press(forDuration: 1.05)
    XCTAssertTrue(app.staticTexts["收到提示后，本次算辅助完成。"].exists)
    tap("关闭")
    XCTAssertNotEqual(control("video").value as? String, "当前提示的按钮")
    try await finishRecovery()
    checkHistory("独立恢复")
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
    checkHistory("辅助完成")
  }
}
