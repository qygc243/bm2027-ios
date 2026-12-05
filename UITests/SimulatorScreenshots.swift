import XCTest

final class SimulatorScreenshots: XCTestCase {
    @MainActor
    func testDesksAndSimulations() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()

        require(app.buttons["模拟下一场"])
        capture("bm-home")

        app.buttons["阵容"].tap()
        require(app.staticTexts["首发阵容"])
        capture("bm-lineup")

        app.buttons["比赛"].tap()
        require(app.staticTexts["先模拟一场比赛"])
        capture("bm-result-empty")

        app.buttons["交易"].tap()
        require(app.staticTexts["薪资检查"])
        capture("bm-trade")

        app.buttons["赛程"].tap()
        app.buttons["模拟下一场"].tap()
        require(app.staticTexts["技术统计"])
        capture("bm-result")

        app.buttons["赛程"].tap()
        require(app.staticTexts["2025–26 常规赛 · 第 2 比赛日"])
        app.buttons["模拟到…"].tap()
        let batch = app.buttons["接下来 15 场"]
        require(batch)
        batch.tap()
        require(app.staticTexts["技术统计"])
        app.buttons["赛程"].tap()
        require(app.staticTexts["2025–26 常规赛 · 第 17 比赛日"])
    }

    @MainActor
    private func require(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 15), "\(element) did not appear", file: file, line: line)
    }

    @MainActor
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
