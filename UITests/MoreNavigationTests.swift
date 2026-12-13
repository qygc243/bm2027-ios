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
}
