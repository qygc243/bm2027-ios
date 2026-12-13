import XCTest

final class MoreNavigationTests: XCTestCase {
    private func checkPage(_ title: String) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugMore"]
        app.launch()
        defer { app.terminate() }
        let entry = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ OR label == %@", "more-entry-" + title, title)
        ).firstMatch
        if !entry.waitForExistence(timeout: 5) {
            let more = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "更多")).firstMatch
            if more.exists && more.isHittable { more.tap() }
        }
        for _ in 0..<4 {
            if entry.waitForExistence(timeout: 2) && entry.isHittable { break }
            app.swipeUp()
        }
        guard entry.exists && entry.isHittable else {
            print(app.debugDescription)
            return XCTFail("菜单项不可用 " + title)
        }
        entry.tap()
        let bar = app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout: 8))
        if title == "联盟编辑" {
            XCTAssertFalse(bar.buttons["新开档"].exists)
        }
        XCTAssertEqual(app.state, .runningForeground)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = title
        image.lifetime = .keepAlways
        add(image)
        bar.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 8))
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testGrowth() { checkPage("成长履历") }
    func testPlayerComparison() { checkPage("球员对比") }
    func testHistory() { checkPage("名人堂 · 历史") }
    func testSettings() { checkPage("游戏设置") }
    func testLeagueEditor() { checkPage("联盟编辑") }

    func testNewCareerOpensFromLaunchHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-debugLaunchHome"]
        app.launch()
        defer { app.terminate() }
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "新开档")).firstMatch
        guard button.waitForExistence(timeout: 10) else { return XCTFail("首页缺少新开档入口") }
        button.tap()
        XCTAssertTrue(app.staticTexts["新建存档"].waitForExistence(timeout: 8))
    }

    func testLiveReplayHeaderStaysStillAcrossUpdates() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugLiveReplay"]
        app.launch()
        defer { app.terminate() }
        let skip = app.buttons["跳至终场 ›"]
        XCTAssertTrue(skip.waitForExistence(timeout: 15))
        skip.tap()
        app.buttons["8×"].tap()
        app.buttons["重播"].tap()

        let counter = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '已播'")).firstMatch
        let filter = app.buttons.matching(NSPredicate(format: "label CONTAINS '仅看精彩'")).firstMatch
        let scoreSeparator = app.staticTexts[":"].firstMatch
        let anchors = [scoreSeparator, skip, filter]
        let frames = anchors.map(\.frame)
        for index in 1...2 {
            let previous = counter.label
            let changed = NSPredicate(format: "label != %@", previous)
            let advanced = XCTNSPredicateExpectation(predicate: changed, object: counter)
            wait(for: [advanced], timeout: 5)
            XCTAssertEqual(anchors.map(\.frame), frames)
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = "直播刷新\(index)"
            image.lifetime = .keepAlways
            add(image)
        }
    }
}
