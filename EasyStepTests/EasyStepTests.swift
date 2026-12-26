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
      "testListening": "voiceSample", "testRecognizerError": "voiceFailure",
      "testIncompleteSpeech": "voicePartial", "testCancelledSpeech": "voiceDelayed",
      "testWeChatTutorContinuity": "voiceDelayed", "testOnlineVoice": "voiceSample",
      "testSpeechSilence": "voiceSilence", "testGuided": "voiceSilence",
      "testFreePractice": "voiceSilence", "testNoHelpMenu": "voiceSilence",
    ]
    // Isolated tests must not open the host microphone when tapping the avatar.
    app.launchEnvironment["EASYSTEP_FIXTURE"] =
      fixtures.first(where: { name.contains($0.key) })?.value ?? "voiceUnavailable"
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
  private func dialDaughter() {
    tap("daughter")
    tap("chatPlus")
    // Wait for the tools to finish sliding into place.
    XCTAssertTrue(control("chatVideo").wait(for: \.isHittable, toEqual: true, timeout: 3))
    tap("chatVideo")
    tap("confirmVideo")
  }

  func testWeChatDialing() async throws {
    tap("T1")
    XCTAssertTrue(app.staticTexts["微信"].exists)
    XCTAssertEqual(control("daughter").label, "女儿")
    XCTAssertFalse(app.buttons["用样例画面"].exists)
    let tutor = control("tutor")
    let caption = app.staticTexts["speechCaption"].firstMatch
    func checkStep(_ name: String, _ instruction: String, _ target: String) {
      XCTAssertTrue(caption.wait(for: \.label, toEqual: instruction, timeout: 3))
      XCTAssertEqual(tutor.label, "小栗正在说话，轻点语音提问")
      XCTAssertTrue(tutor.isHittable)
      XCTAssertFalse(caption.frame.intersects(control(target).frame))
      picture(name)
    }
    checkStep("微信列表", "请点“女儿”，打开聊天。", "daughter")
    tap("daughter")
    checkStep("女儿聊天", "请点聊天框右边的加号。", "chatPlus")
    tap("chatPlus")
    checkStep("更多功能", "请点第一排的“视频通话”。", "chatVideo")
    tap("chatTransfer")
    XCTAssertTrue((tutor.value as? String ?? "").contains("金色光圈"))
    tap("chatVideo")
    checkStep("通话选择", "再点一次“视频通话”，和女儿通话。", "confirmVideo")
    tap("audioCall")
    XCTAssertTrue((tutor.value as? String ?? "").contains("只能听声音"))
    tap("cancelCall")
    XCTAssertTrue(control("chatVideo").isHittable)
    tap("chatPlus")
    XCTAssertFalse(app.buttons["chatVideo"].exists)
    tap("chatBack")
    XCTAssertTrue(control("daughter").isHittable)
    tap("chatBack")
    tap("T2")
    tap("daughter")
    tap("chatPlus")
    tap("chatVideo")
    tap("audioCall")
    tap("confirmVideo")
    tap("关闭")
    XCTAssertEqual(tutor.value as? String, "请点第一排的“视频通话”。")
    XCTAssertTrue(control("chatVideo").isHittable)
    tap("chatVideo")
    tap("confirmVideo")
    tap("用样例画面")
    assertGuide("请点右边的摄像头，打开画面。", target: "video")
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
    XCTAssertTrue(caption.wait(for: \.label, toEqual: "我想", timeout: 2))
    XCTAssertTrue(control("说完了").isHittable)
    tap("取消")
    XCTAssertFalse(caption.exists)
    tap("chatPlus")
    tap("chatVideo")
    tutor.tap()
    XCTAssertTrue(control("说完了").isHittable)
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
    enterQuestion("下一步点哪里")
    XCTAssertTrue(app.staticTexts["自由练习 · 女儿聊天 · 尚未通话"].exists)
    tap("在本机回答")
    XCTAssertTrue(app.staticTexts["speechCaption"].firstMatch.wait(
      for: \.label, toEqual: "请点聊天框右边的加号。", timeout: 3))
    tap("chatPlus")
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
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
    XCTAssertEqual(control("tutor").label, "语音助手小栗，轻点语音提问，拖动换位置")
    XCTAssertFalse(app.staticTexts["speechCaption"].exists)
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
    dialDaughter()
    assertQuietPractice()
    tap("hang")
    tap("再来一次")
    dialDaughter()
    assertQuietPractice()
    tap("hang")
    tap("返回首页")
    tap("T1")
    dialDaughter()
    tap("用样例画面")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
  }
  func testListeningPauseThenReview() async throws {
    tap("T3")
    dialDaughter()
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
  func testRecognizerErrorAfterFinish() async throws {
    tap("T3")
    dialDaughter()
    tap("tutor")
    try await wait(2.6)
    tap("说完了")
    XCTAssertTrue(app.staticTexts["本机语音识别不可用，请输入文字。"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.textFields["您的问题"].exists)
    XCTAssertTrue(app.buttons["核对问题"].exists)
  }
  func testIncompleteSpeechCanBeEdited() async throws {
    tap("T3")
    dialDaughter()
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
    dialDaughter()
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
    dialDaughter()
    tap("tutor")
    tap("说完了")
    XCTAssertTrue(app.staticTexts["没听清，请再说一次或打字。"].waitForExistence(timeout: 3))
    XCTAssertFalse(app.buttons["确认发送"].exists)
    tap("重新说")
    try await wait(9)
    XCTAssertTrue(control("说完了").isHittable)
    XCTAssertTrue(app.staticTexts["没听清，请再说一次或打字。"].waitForExistence(timeout: 5))
    tap("重新说")
    tap("取消")
    assertQuietPractice()
  }
  func testVoiceFallbackInFreePractice() {
    tap("T3")
    dialDaughter()
    tap("tutor")
    XCTAssertTrue(app.staticTexts["本机语音识别不可用，请输入文字。"].waitForExistence(timeout: 3))
    XCTAssertTrue(app.textFields["您的问题"].exists)
    tap("关闭")
    assertQuietPractice()
  }
  func testOnlyInsetSwapsFeeds() {
    tap("T1")
    dialDaughter()
    tap("用样例画面")
    let main = app.images["mainFeed"]
    let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
    XCTAssertFalse(app.buttons["mainFeed"].exists)
    XCTAssertEqual(main.label, "对方画面")
    center.tap()
    XCTAssertEqual(main.label, "对方画面")
    XCTAssertTrue(control("inset").label.contains("前置"))
    tap("inset")
    XCTAssertTrue(main.label.contains("前置"))
    center.tap()
    XCTAssertTrue(main.label.contains("前置"))
    XCTAssertTrue(control("inset").label.contains("对方画面"))
    tap("inset")
    XCTAssertEqual(main.label, "对方画面")
  }
  private func assertCompleted() {
    let title = app.staticTexts["outcome"]
    XCTAssertTrue(title.waitForExistence(timeout: 4))
    XCTAssertEqual(title.label, "已完成")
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
    picture("首页")
    tap("T1")
    dialDaughter()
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
    tap("再来一次")
    dialDaughter()
    tap("用样例画面")
    tap("pause")
    tap("继续通话")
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
    dialDaughter()
    XCTAssertFalse(app.switches["lessonReading"].exists)
    tap("用样例画面")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
    XCTAssertTrue(app.staticTexts["小栗"].exists)
    XCTAssertTrue(control("tutor").wait(for: \.label, toEqual: "语音助手小栗，轻点语音提问，拖动换位置", timeout: 7))
    XCTAssertFalse(app.staticTexts["speechCaption"].firstMatch.exists)
    tap("pause")
    tap("重新开始")
    dialDaughter()
    tap("用样例画面")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
  }
  func testAutomaticRecoveryGuide() {
    tap("T2")
    dialDaughter()
    tap("用样例画面")
    assertGuide("请点右边的摄像头，打开画面。", target: "video")
    picture("进入恢复练习")
    tap("video")
    assertGuide("请点右下角的双箭头，给家人看看花。", target: "flip")
    tap("flip")
    assertGuide("请再点一次右下角的双箭头，切回自己。", target: "flip")
    tap("pause")
    tap("继续通话")
    assertGuide("请再点一次右下角的双箭头，切回自己。", target: "flip")
    tap("flip")
    assertCompleted()
    tap("返回首页")
    XCTAssertTrue(control("T3").isHittable)
  }

  private func enterQuestion(_ text: String) {
    tap("tutor")
    let field = app.textFields["您的问题"].firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 4))
    field.tap()
    field.typeText(text)
    // The software keyboard can still be moving the panel after typeText returns.
    let review = control("核对问题")
    XCTAssertTrue(review.wait(for: \.isHittable, toEqual: true, timeout: 3))
    review.tap()
  }
  func testPrivacyAndFallback() {
    startRecovery()
    enterQuestion("我不想让她看见我。")
    tap("在本机回答")
    assertGuide("想关着画面，还是展示东西？", target: nil)
    XCTAssertFalse(app.buttons["保持关闭"].exists)
    XCTAssertFalse(app.buttons["展示东西"].exists)
    enterQuestion("保持关闭")
    tap("在本机回答")
    assertGuide("画面已关，可以保持这样。", target: nil)
    XCTAssertFalse(control("flip").isEnabled)
  }
  func submitExample() {
    enterQuestion("想给家人看花，怎么黑了？")
    picture("核对问题")
    tap("确认发送")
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
    submitExample()
    XCTAssertTrue(app.staticTexts["暂时无法回答，请修改问题或稍后再试。"].waitForExistence(timeout: 8))
    XCTAssertEqual(app.textFields["您的问题"].firstMatch.value as? String, "想给家人看花，怎么黑了？")
    XCTAssertFalse(app.buttons["直接选问题"].exists)
    picture("无法回答返回输入")
    tap("核对问题")
    tap("确认发送")
    tap("video")
    try await wait(5.5)
    XCTAssertFalse(app.staticTexts["暂时无法回答，请修改问题或稍后再试。"].exists)
    tap("flip")
    try await wait()
    tap("flip")
    assertCompleted()
  }
  func startRecovery() {
    tap("T2")
    dialDaughter()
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
    dialDaughter()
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
    dialDaughter()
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
    tap("用样例重新开始")
    dialDaughter()
    XCTAssertTrue(control("inset").label.contains("样例画面，前置"))
    tap("flip")
    try await wait()
    tap("flip")
    assertCompleted()
  }
  func testVoiceFallback() async throws {
    startRecovery()
    tap("tutor")
    tap("重新说")
    XCTAssertTrue(app.staticTexts["本机语音识别不可用，请输入文字。"].waitForExistence(timeout: 3))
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
    tap("继续通话")
    try await wait(5.2)
    XCTAssertFalse(app.staticTexts["暂时无法回答，请修改问题或稍后再试。"].exists)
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
    tap("daughter")
    tap("chatPlus")
    try await wait(0.4)
    picture("大字更多功能")
    tap("chatVideo")
    tap("confirmVideo")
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

  func testPrivateInputBlocked() {
    startRecovery()
    enterQuestion("0000-0000")
    XCTAssertTrue(app.staticTexts["请输入 1–120 字，请勿包含号码、邮箱或密码。"].waitForExistence(timeout: 3))
    XCTAssertFalse(app.buttons["确认发送"].exists)
  }

  func testOnline() async throws {
    try XCTSkipUnless(app.launchArguments.contains("-liveModel"), "需显式启用千问合成问句联调")
    startRecovery()
    submitExample()
    let hasIntent = NSPredicate(format: "value == %@", "show_item")
    let result = XCTNSPredicateExpectation(
      predicate: hasIntent, object: app.buttons["tutor"].firstMatch)
    let status = await XCTWaiter.fulfillment(of: [result], timeout: 15)
    if app.staticTexts["暂时无法回答，请修改问题或稍后再试。"].exists {
      picture("联网回退")
      let reason = app.staticTexts["暂时无法回答，请修改问题或稍后再试。"].label
      XCTFail("千问在线请求未通过。\(reason)")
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
  func testOnlineVoice() async throws {
    try XCTSkipUnless(app.launchArguments.contains("-liveModel"), "仅联调时发送应用自带的合成音频")
    tap("设置")
    let toggle = app.switches["千问语音提问"].firstMatch
    XCTAssertTrue(toggle.waitForExistence(timeout: 4))
    XCTAssertEqual(toggle.value as? String, "0")
    toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    XCTAssertEqual(toggle.value as? String, "1")
    tap("关闭")
    startRecovery()
    tap("tutor")
    XCTAssertTrue(app.staticTexts["核对语音"].waitForExistence(timeout: 20))
    XCTAssertFalse(app.buttons["确认发送"].exists)
    tap("试听录音")
    XCTAssertTrue(app.buttons["停止试听"].waitForExistence(timeout: 3))
    tap("停止试听")
    tap("发送语音")
    let tutor = control("tutor")
    let result = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "value == %@", "show_item:pcm"), object: tutor)
    let status = await XCTWaiter.fulfillment(of: [result], timeout: 20)
    XCTAssertEqual(status, .completed)
    XCTAssertTrue(app.staticTexts["speechCaption"].firstMatch.wait(
      for: \.label, toEqual: "打开后先看到自己。", timeout: 3))
    XCTAssertFalse(control("flip").isEnabled)
    XCTAssertEqual(control("video").label, "摄像头已关")
    picture("千问音频回答")
  }
}
