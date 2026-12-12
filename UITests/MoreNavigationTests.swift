import XCTest

final class MoreNavigationTests: XCTestCase {
    private func checkPage(_ title: String) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugMore"]
        app.launch()
        defer { app.terminate() }
        let entry = app.buttons["more-entry-" + title]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        for _ in 0..<4 where !entry.isHittable { app.swipeUp() }
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        let bar = app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout: 8))
        XCTAssertEqual(app.state, .runningForeground)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = title
        image.lifetime = .keepAlways
        add(image)
        bar.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testGrowth() { checkPage("成长履历") }
    func testPlayerComparison() { checkPage("球员对比") }
    func testHistory() { checkPage("名人堂 · 历史") }
    func testSettings() { checkPage("游戏设置") }
}
