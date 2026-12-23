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
    if name.contains("testPersistence") {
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
  func testGuided() async throws {
    _ = control("T1")
    picture("首页")
    tap("T1")
    tap("用样例画面")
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
    XCTAssertTrue(control("mainFeed").label.contains("后置"))
    tap("flip")
    XCTAssertEqual(app.staticTexts["outcome"].label, "辅助完成")
    picture("结果")
    tap("再练一次")
    tap("用样例画面")
    tap("pause")
    tap("继续练习")
    tap("hang")
    XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 4))
    XCTAssertEqual(app.staticTexts["outcome"].label, "通话已结束")
  }
  func testIndependentAndAssisted() async throws {
    tap("我想自己试")
    tap("恢复画面")
    tap("用样例画面")
    XCTAssertFalse(control("flip").isEnabled)
    tap("tutor")
    tap("video")
    tap("flip")
    try await wait()
    tap("flip")
    XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 4))
    XCTAssertEqual(app.staticTexts["outcome"].label, "独立恢复")
    tap("这次有人帮我")
    XCTAssertEqual(app.staticTexts["outcome"].label, "辅助完成")
    tap("撤销“有人帮忙”")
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
    XCTAssertTrue(app.staticTexts["outcome"].waitForExistence(timeout: 4))
    XCTAssertEqual(app.staticTexts["outcome"].label, "辅助完成")
    tap("记录 ›")
    picture("我的练习")
    tap("清空")
    tap("保留记录")
    tap("清空")
    tap("确认清空")
    XCTAssertTrue(app.staticTexts["还没有记录"].waitForExistence(timeout: 3))
  }
  func testPrivacyAndFallback() async throws {
    tap("我想自己试")
    tap("恢复画面")
    tap("用样例画面")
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
    tap("我想自己试")
    tap("恢复画面")
    tap("用样例画面")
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
    XCTAssertEqual(app.staticTexts["outcome"].label, "独立恢复")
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
  func testOnline() throws {
    try XCTSkipUnless(app.launchArguments.contains("-liveModel"), "需显式启用同济合成问句联调")
    tap("我想自己试")
    tap("恢复画面")
    tap("用样例画面")
    submitExample()
    let hasIntent = NSPredicate(format: "value == %@", "show_item")
    let result = XCTNSPredicateExpectation(
      predicate: hasIntent, object: app.buttons["tutor"].firstMatch)
    let status = XCTWaiter.wait(for: [result], timeout: 8)
    if app.staticTexts["AI 暂不可用，请直接选问题。"].exists {
      picture("联网回退")
      let reason = app.staticTexts["AI 暂不可用，请直接选问题。"].value as? String ?? "unknown"
      if ["configuration", "invalidReply", "unknown"].contains(reason) {
        XCTFail(reason)
        return
      }
      throw XCTSkip("同济在线请求未通过，已确认固定菜单可达。\(reason)")
    }
    XCTAssertEqual(status, .completed)
    XCTAssertFalse(control("flip").isEnabled)
  }
}
