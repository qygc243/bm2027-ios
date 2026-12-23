import XCTest

final class MoreNavigationTests: XCTestCase {
    private func checkPage(
        _ title: String, barTitle: String? = nil, swipeBack: Bool = false,
        onPage: ((XCUIApplication) -> Void)? = nil
    ) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugMore"]
        // launch() replaces any existing process. Leave teardown to XCTest after the navigation assertions.
        app.launch()
        let entry = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ OR label == %@", "more-entry-" + title, title)
        ).firstMatch
        let more = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "更多")).firstMatch
        if !entry.waitForExistence(timeout: 5) {
            if more.exists && more.isHittable { more.tap() }
        }
        let tabTop = more.exists ? more.frame.minY : app.frame.maxY
        for _ in 0..<4 {
            if entry.waitForExistence(timeout: 2) && entry.isHittable && entry.frame.maxY <= tabTop { break }
            app.swipeUp()
        }
        guard entry.exists && entry.isHittable else {
            print(app.debugDescription)
            return XCTFail("菜单项不可用 " + title)
        }
        entry.tap()
        let bar = app.navigationBars[barTitle ?? title]
        XCTAssertTrue(bar.waitForExistence(timeout: 8))
        let back = bar.buttons.element(boundBy: 0)
        XCTAssertTrue(back.isHittable)
        XCTAssertLessThanOrEqual(back.frame.width, 54, "返回按钮不应带上级页面文字")
        if title == "联盟编辑" {
            XCTAssertFalse(bar.buttons["新开档"].exists)
        }
        XCTAssertEqual(app.state, .runningForeground)
        if title != "素材包导入" {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = title
            image.lifetime = .keepAlways
            add(image)
        }
        onPage?(app)
        if swipeBack {
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5))
            edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        } else {
            back.tap()
        }
        XCTAssertTrue(bar.waitForNonExistence(timeout: 8))
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testGrowth() { checkPage("成长履历") }
    func testManagerAchievements() {
        checkPage("经理成就", swipeBack: true) { app in
            XCTAssertTrue(app.staticTexts["生涯荣誉"].exists)
            app.buttons["未达成"].tap()
            XCTAssertTrue(app.staticTexts["改写历史"].waitForExistence(timeout: 5))
            app.buttons["经典战役"].tap()
            XCTAssertTrue(app.buttons["经典战役"].isSelected)
            app.buttons["全部成就"].tap()
            XCTAssertTrue(app.staticTexts["开门红"].waitForExistence(timeout: 5))
        }
    }
    func testPlayerComparison() { checkPage("球员对比") }
    func testHistory() { checkPage("名人堂 · 历史") }
    func testSettings() {
        checkPage("游戏设置") { app in
            let assets = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "素材包与头像管理")).firstMatch
            XCTAssertTrue(assets.waitForExistence(timeout: 5))
            if !assets.isHittable { app.swipeUp() }
            assets.tap()
            let bar = app.navigationBars["素材包"]
            XCTAssertTrue(bar.waitForExistence(timeout: 8))
            XCTAssertEqual(bar.buttons.count, 1)
            let back = bar.buttons.firstMatch
            XCTAssertLessThanOrEqual(back.frame.width, 54)
            back.tap()
            XCTAssertTrue(app.navigationBars["游戏设置"].waitForExistence(timeout: 8))
        }
    }
    func testLeagueEditor() { checkPage("联盟编辑") }

    func testDraftReplacementConfirmationAndMultiPick() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugDraftEditor"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        let history = app.buttons["历史选秀"]
        XCTAssertTrue(history.waitForExistence(timeout: 15))
        history.tap()
        let year = app.buttons["1984 经典届"]
        XCTAssertTrue(year.waitForExistence(timeout: 5))
        year.tap()
        let confirm = app.alerts.buttons["确认替换"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "整届替换确认"
        image.lifetime = .keepAlways
        add(image)
        app.alerts.buttons["取消"].tap()
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: year)
        wait(for: [ready], timeout: 10)
        year.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let result = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '本届名单已替换'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        app.buttons["球员库多选"].firstMatch.tap()
        let pack = app.buttons["灌篮高手"]
        XCTAssertTrue(pack.waitForExistence(timeout: 5))
        pack.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS '灌篮高手 ·'")).firstMatch.tap()
        app.buttons["替换(1)"].tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let single = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '导入 1 人'")).firstMatch
        XCTAssertTrue(single.waitForExistence(timeout: 8))
    }

    func testInjuryCenterSwipeBack() { checkPage("伤病中心", swipeBack: true) }
    func testAssetPackBack() { checkPage("素材包导入", barTitle: "素材包") }

    func testLaunchAssetPackHasOnlyDone() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugLaunchHome"]
        app.launch()
        defer { app.terminate() }
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "素材包")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()
        let bar = app.navigationBars["素材包"]
        XCTAssertTrue(bar.waitForExistence(timeout: 8))
        XCTAssertEqual(bar.buttons.count, 1)
        bar.buttons["完成"].tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 8))
        XCTAssertTrue(entry.isHittable)
    }

    func testPhotoPickerToAvatarCrop() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugPlayerEditor", "1"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        let avatar = app.buttons["换头像"]
        XCTAssertTrue(avatar.waitForExistence(timeout: 12))
        avatar.tap()
        let picker = app.buttons["从相册选择"]
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        picker.tap()
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        guard photo.waitForExistence(timeout: 8) else {
            throw XCTSkip("模拟器没有可选择的相册照片")
        }
        func tapPhoto() {
            // iOS 26 can report a visible Photos grid cell as not hittable.
            let frame = photo.frame
            XCTAssertTrue(app.frame.contains(frame))
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        }
        tapPhoto()
        let crop = app.staticTexts["调整头像"]
        XCTAssertTrue(crop.waitForExistence(timeout: 10))
        app.buttons["cancel-avatar-crop"].tap()
        XCTAssertTrue(crop.waitForNonExistence(timeout: 6))
        XCTAssertTrue(picker.waitForExistence(timeout: 6))
        picker.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 8))
        tapPhoto()
        XCTAssertTrue(crop.waitForExistence(timeout: 10))
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "本地相册裁剪"
        image.lifetime = .keepAlways
        add(image)
        app.buttons["完成"].tap()
        XCTAssertTrue(avatar.waitForExistence(timeout: 6))
        app.buttons["保存"].tap()
        XCTAssertTrue(avatar.waitForNonExistence(timeout: 8))
        app.terminate()
        app.launch()
        XCTAssertTrue(avatar.waitForExistence(timeout: 12))
        avatar.tap()
        let custom = app.segmentedControls.buttons["我的图片"]
        XCTAssertTrue(custom.waitForExistence(timeout: 8))
        custom.tap()
        XCTAssertTrue(app.scrollViews.buttons["我的图片"].firstMatch.waitForExistence(timeout: 6))
    }

    func testTradeProposalPagingAndLoad() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugMore"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["交易"].waitForExistence(timeout: 12))
        app.buttons["交易"].tap()
        let addAssets = app.buttons["球员 / 选秀权"].firstMatch
        XCTAssertTrue(addAssets.waitForExistence(timeout: 8))
        addAssets.tap()
        let player = app.cells.buttons.firstMatch
        XCTAssertTrue(player.waitForExistence(timeout: 8))
        player.tap()
        app.buttons["完成"].tap()
        let seek = app.buttons["寻求报价（全联盟）"]
        XCTAssertTrue(seek.waitForExistence(timeout: 8))
        let bottomTab = app.buttons["更多"].firstMatch
        if seek.frame.maxY >= bottomTab.frame.minY { app.swipeUp(velocity: .slow) }
        XCTAssertLessThan(seek.frame.maxY, bottomTab.frame.minY)
        XCTAssertTrue(seek.isHittable && seek.isEnabled)
        seek.tap()
        func number(_ page: Int) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "\(page) / ")).firstMatch
        }
        XCTAssertTrue(number(1).waitForExistence(timeout: 20))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.43))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.43))
        for (index, left) in [(2, true), (3, true), (2, false)] {
            let from = left ? start : end
            let to = left ? end : start
            from.press(forDuration: 0.05, thenDragTo: to)
            let current = number(index)
            XCTAssertTrue(current.waitForExistence(timeout: 5))
            XCTAssertTrue(current.isHittable)
        }
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "切换报价"
        image.lifetime = .keepAlways
        add(image)
        let outgoing = app.staticTexts["trade-player-2"]
        XCTAssertTrue(outgoing.waitForExistence(timeout: 5))
        if !outgoing.isHittable { app.swipeUp() }
        outgoing.press(forDuration: 0.6)
        XCTAssertTrue(app.staticTexts["球员详情"].waitForExistence(timeout: 5))
        app.buttons["返回"].firstMatch.tap()
        XCTAssertTrue(number(2).waitForExistence(timeout: 5))
        let load = app.buttons["load-trade-2"]
        XCTAssertTrue(load.waitForExistence(timeout: 5))
        XCTAssertTrue(load.isHittable)
        let barFrame = load.frame
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        XCTAssertEqual(load.frame, barFrame)
        let fixed = XCTAttachment(screenshot: app.screenshot())
        fixed.name = "报价卡上滑后底栏固定"
        fixed.lifetime = .keepAlways
        add(fixed)
        load.tap()
        XCTAssertTrue(number(2).waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["提交报价"].waitForExistence(timeout: 6))
        let force = app.buttons["force-trade"]
        XCTAssertTrue(force.waitForExistence(timeout: 5))
        for _ in 0..<3 where !force.isHittable || force.frame.maxY >= bottomTab.frame.minY {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertLessThan(force.frame.maxY, bottomTab.frame.minY)
        XCTAssertTrue(force.isEnabled)
        let desk = XCTAttachment(screenshot: app.screenshot())
        desk.name = "单笔强制交易"
        desk.lifetime = .keepAlways
        add(desk)
        force.tap()
        let confirm = app.alerts.buttons["确认成交"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        let prompt = XCTAttachment(screenshot: app.screenshot())
        prompt.name = "强制交易确认"
        prompt.lifetime = .keepAlways
        add(prompt)
        app.alerts.buttons["取消"].tap()
        XCTAssertTrue(app.buttons["提交报价"].isEnabled)
        force.tap()
        confirm.tap()
        let completed = app.alerts.staticTexts["交易完成，双方名单已更新。"]
        XCTAssertTrue(completed.waitForExistence(timeout: 8))
        app.alerts.buttons["确定"].tap()
        XCTAssertFalse(force.isEnabled)
        XCTAssertFalse(app.buttons["提交报价"].exists)
    }

    func testFreeAgencyShowsWhoCanBeSigned() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugMore"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        let entry = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ OR label == %@", "more-entry-自由市场", "自由市场")
        ).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 12))
        entry.tap()
        let filter = app.buttons["fa-only-signable"]
        XCTAssertTrue(filter.waitForExistence(timeout: 10))
        let badge = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '可签'")).firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "自由市场签约资格"
        image.lifetime = .keepAlways
        add(image)
        filter.tap()
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["工资空间不足"].exists)
        XCTAssertFalse(app.staticTexts["阵容已满"].exists)
    }

    func testOverviewNextGameCardDoesNotInterceptTrainingTab() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugMore"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        let team = app.buttons["球队"].firstMatch
        XCTAssertTrue(team.waitForExistence(timeout: 12))
        team.tap()
        XCTAssertTrue(app.staticTexts["最近 10 场"].waitForExistence(timeout: 5))
        let inset = app.buttons["概览"].firstMatch.frame.minX
        let right = app.frame.width - inset
        func openTab(_ name: String) {
            let tab = app.buttons[name].firstMatch
            let middle = app.buttons["数据"].firstMatch
            if tab.frame.maxX > right + 1 { middle.swipeLeft() }
            if tab.frame.minX < inset - 1 { middle.swipeRight() }
            XCTAssertGreaterThanOrEqual(tab.frame.minX, inset - 1)
            XCTAssertLessThanOrEqual(tab.frame.maxX, right + 1)
            XCTAssertTrue(tab.isHittable)
            tab.tap()
        }
        openTab("训练")
        XCTAssertTrue(app.staticTexts["全队训练"].waitForExistence(timeout: 10))
        openTab("概览")
        let matchup = app.buttons.matching(NSPredicate(format: "label CONTAINS 'NEXT GAME'")).firstMatch
        XCTAssertTrue(matchup.waitForExistence(timeout: 5))
        matchup.tap()
        XCTAssertTrue(app.staticTexts["赛季数据对比"].waitForExistence(timeout: 5))
    }

    func testLineupFitsScreenWidth() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugLineupScene", "default"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        let auto = app.buttons["自动排阵"]
        let clear = app.buttons["清除"]
        XCTAssertTrue(auto.waitForExistence(timeout: 15))
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        let overview = app.buttons["概览"].firstMatch
        overview.tap()
        XCTAssertTrue(app.staticTexts["最近 10 场"].waitForExistence(timeout: 5))
        let record = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '部第' AND label CONTAINS '胜'")).firstMatch
        let recordFrame = record.frame
        let tabs = overview.frame
        func checkHeader(_ tab: XCUIElement) {
            let frame = record.frame
            XCTAssertEqual(frame.minX, recordFrame.minX, accuracy: 0.5)
            XCTAssertEqual(frame.minY, recordFrame.minY, accuracy: 0.5)
            XCTAssertEqual(frame.height, recordFrame.height, accuracy: 0.5)
            XCTAssertEqual(tab.frame.minY, tabs.minY, accuracy: 0.5)
            XCTAssertEqual(tab.frame.height, tabs.height, accuracy: 0.5)
        }
        capture("球队概览")

        app.buttons["阵容"].firstMatch.tap()
        XCTAssertTrue(auto.waitForExistence(timeout: 5))
        checkHeader(overview)
        let width = app.windows.firstMatch.frame.width
        XCTAssertEqual(auto.frame.minX, tabs.minX, accuracy: 1)
        XCTAssertEqual(auto.frame.minX, width - clear.frame.maxX, accuracy: 2, "底栏左右边距应对称")
        capture("阵容页宽度")
        let bar = auto.frame
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["轮休"].firstMatch.isHittable)
        XCTAssertEqual(auto.frame, bar)

        let training = app.buttons["训练"].firstMatch
        if !training.isHittable { app.buttons["数据"].firstMatch.swipeLeft() }
        training.tap()
        XCTAssertTrue(app.staticTexts["全队训练"].waitForExistence(timeout: 5))
        checkHeader(training)
        XCTAssertLessThanOrEqual(training.frame.maxX, width - tabs.minX + 1)
        XCTAssertEqual(app.staticTexts["全队训练"].frame.minX, tabs.minX + 12, accuracy: 1)
        capture("全队训练")
        app.swipeUp()
        XCTAssertFalse(app.staticTexts["全队训练"].isHittable)
    }

    func testSeasonEndFinalsTradeHistoryAndCoachSlider() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugAwardsScene", "history"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        func shot(_ name: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        // 预览要在后台模拟完整赛季，CI 机器较慢。
        XCTAssertTrue(app.buttons["排名"].waitForExistence(timeout: 300))
        app.buttons["排名"].firstMatch.tap()
        app.buttons["对阵图"].firstMatch.tap()
        let finals = app.staticTexts["总决赛"].firstMatch
        XCTAssertTrue(finals.waitForExistence(timeout: 5))
        for _ in 0..<4 where !finals.isHittable { app.swipeUp() }
        sleep(1)
        shot("总决赛比分")

        app.buttons["交易"].firstMatch.tap()
        let historyTab = app.buttons["交易记录"].firstMatch
        XCTAssertTrue(historyTab.waitForExistence(timeout: 5))
        let started = Date()
        historyTab.tap()
        XCTAssertTrue(app.buttons["联盟"].firstMatch.waitForExistence(timeout: 5))
        let elapsed = Date().timeIntervalSince(started)
        sleep(1)
        shot("交易记录")
        for _ in 0..<3 { app.swipeUp() }
        shot("交易记录下滑")
        XCTAssertLessThan(elapsed, 4, "交易记录应很快打开")

        // The coach slider reloads the saved season, replacing the in-memory season preview.
        app.buttons["更多"].firstMatch.tap()
        let entry = app.descendants(matching: .any)["more-entry-经理成就"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        if !entry.isHittable { app.swipeUp() }
        entry.tap()
        app.buttons["经典战役"].tap()
        let comeback = app.buttons["classic-comeback"].firstMatch
        XCTAssertTrue(comeback.waitForExistence(timeout: 8))
        shot("经典战役")
        comeback.tap()
        XCTAssertEqual(comeback.value as? String, "已展开")
        shot("逆转分节比分")
        let star = app.buttons["classic-scoring"].firstMatch
        if !star.exists || !star.isHittable { app.swipeUp() }
        XCTAssertTrue(star.waitForExistence(timeout: 8))
        app.navigationBars["经理成就"].buttons.element(boundBy: 0).tap()

        app.buttons["球队"].firstMatch.tap()
        app.buttons["教练"].firstMatch.tap()
        let slider = app.descendants(matching: .any)["coach-slider-整体风格"]
        for _ in 0..<5 where !slider.exists || !slider.isHittable { app.swipeUp() }
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        let before = slider.value as? String
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)))
        sleep(1)
        XCTAssertEqual(slider.value as? String, "0%", "拖到最左应为 0%")
        XCTAssertNotEqual(before, "0%")
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
        sleep(1)
        XCTAssertEqual(slider.value as? String, "75%")
        shot("教练滑块")

    }

    func testLeagueSectionsTour() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugLineupScene", "default"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["自动排阵"].waitForExistence(timeout: 15))
        app.buttons["联盟"].firstMatch.tap()
        XCTAssertTrue(app.buttons["数据榜"].waitForExistence(timeout: 5))
        func shot(_ name: String) {
            sleep(1)
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        shot("排名")
        for scope in ["对阵图", "奖项榜"] {
            app.buttons[scope].firstMatch.tap()
            shot(scope)
        }
        for section in ["数据榜", "球员", "教练", "历史"] {
            app.buttons[section].firstMatch.tap()
            shot(section)
        }
        for scope in ["各项奖项", "名人堂"] {
            app.buttons[scope].firstMatch.tap()
            shot(scope)
        }
        app.buttons["排名"].firstMatch.tap()
        let allTeams = app.buttons["全联盟"].firstMatch
        XCTAssertTrue(allTeams.waitForExistence(timeout: 5))
        allTeams.tap()
        XCTAssertTrue(app.buttons["standing-BOS"].waitForExistence(timeout: 5))
        let row = app.buttons["standing-LAL"]
        for _ in 0..<4 {
            if row.exists && row.isHittable { break }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(row.exists && row.isHittable, "全联盟排名滚动后应可点击湖人")
        let tab = app.buttons["更多"].firstMatch
        if row.frame.maxY >= tab.frame.minY {
            app.swipeUp(velocity: .slow)
            XCTAssertLessThan(row.frame.maxY, tab.frame.minY)
        }
        row.tap()
        XCTAssertTrue(app.buttons["team-profile-阵容"].waitForExistence(timeout: 5), "点排名里的球队应打开球队详情")
        XCTAssertTrue(app.buttons["team-profile-player-0"].exists)
        shot("湖人详情")
        app.buttons["team-profile-薪金"].tap()
        shot("湖人薪金")
        app.buttons["team-profile-阵容"].tap()
        app.buttons["team-profile-player-0"].tap()
        let back = app.buttons["desk-back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "球员详情应使用统一返回按钮")
        shot("球员详情返回按钮")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        XCTAssertTrue(app.buttons["team-profile-阵容"].waitForExistence(timeout: 5), "球员详情应能侧滑返回")
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        XCTAssertTrue(app.buttons["数据榜"].waitForExistence(timeout: 5), "球队详情应能侧滑回到联盟")
    }

    func testTradePageUsesSharedGutters() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugMore"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        let tab = app.buttons["交易"]
        XCTAssertTrue(tab.waitForExistence(timeout: 12))
        let gutter = max(0, (app.frame.width - 540) / 2) + 16
        let injury = app.buttons["伤病中心"].firstMatch
        XCTAssertTrue(injury.waitForExistence(timeout: 5))
        XCTAssertEqual(injury.frame.minX, gutter + 12, accuracy: 1)
        app.buttons["首页"].firstMatch.tap()
        let nextGame = app.buttons["模拟下一场"].firstMatch
        XCTAssertTrue(nextGame.waitForExistence(timeout: 8))
        XCTAssertEqual(nextGame.frame.minX, gutter, accuracy: 1)
        let coach = app.buttons["coach-open"].firstMatch
        if coach.exists {
            XCTAssertEqual(coach.frame.minY, nextGame.frame.minY, accuracy: 1)
            XCTAssertEqual(coach.frame.width, nextGame.frame.width, accuracy: 1)
            XCTAssertGreaterThan(coach.frame.minX, nextGame.frame.maxX)
            XCTAssertEqual(app.frame.width - coach.frame.maxX, gutter, accuracy: 1)
        } else {
            XCTAssertEqual(app.frame.width - nextGame.frame.maxX, gutter, accuracy: 1)
        }
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "首页边距"
        home.lifetime = .keepAlways
        add(home)
        tab.tap()
        let partner = app.buttons.matching(NSPredicate(format: "label CONTAINS '选择交易对象'")).firstMatch
        XCTAssertTrue(partner.waitForExistence(timeout: 8))
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "交易台边距"
        image.lifetime = .keepAlways
        add(image)
        XCTAssertEqual(partner.frame.minX, gutter, accuracy: 1)
        XCTAssertEqual(app.frame.width - partner.frame.maxX, gutter, accuracy: 1)
    }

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

    func testFantasyDraftResumeAndStartCareer() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugLaunchHome"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        func tap(_ label: String) {
            let button = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 15), label)
            button.tap()
        }
        func capture(_ title: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = title
            image.lifetime = .keepAlways
            add(image)
        }
        tap("新开档")
        tap("梦幻选秀")
        tap("首轮随机")
        tap("第 1 顺位")
        capture("梦幻开档")
        tap("进入梦幻选秀")
        let recommend = app.buttons["fantasy-recommend"]
        XCTAssertTrue(recommend.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["#1"].exists)
        capture("梦幻选秀大厅")
        app.buttons["收藏"].firstMatch.tap()
        tap("只看收藏")
        XCTAssertTrue(app.buttons["取消收藏"].firstMatch.exists)
        recommend.tap()
        XCTAssertTrue(app.buttons["选入球队"].waitForExistence(timeout: 5))
        capture("球探报告")
        tap("选入球队")
        XCTAssertTrue(app.staticTexts["#60"].waitForExistence(timeout: 12))
        app.terminate()
        app.launch()
        tap("新开档")
        tap("继续选秀")
        XCTAssertTrue(app.staticTexts["#60"].waitForExistence(timeout: 10))
        tap("全联盟")
        XCTAssertTrue(app.staticTexts["#59"].waitForExistence(timeout: 6))
        tap("自动选完")
        tap("确认托管")
        let save = app.buttons["fantasy-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 20))
        tap("撤回")
        XCTAssertTrue(app.staticTexts["#60"].waitForExistence(timeout: 10))
        tap("自动选完")
        tap("确认托管")
        XCTAssertTrue(save.waitForExistence(timeout: 20))
        capture("梦幻选秀阵容")
        save.tap()
        XCTAssertTrue(app.buttons["save-slot-2"].waitForExistence(timeout: 10))
        app.buttons["save-slot-2"].tap()
        app.buttons["confirm-slot"].tap()
        XCTAssertTrue(app.buttons["更多"].waitForExistence(timeout: 12))
        app.buttons["更多"].tap()
        tap("梦幻选秀回顾")
        XCTAssertTrue(app.staticTexts["#1"].waitForExistence(timeout: 8))
        capture("梦幻选秀回顾")
    }

    func testSaveSlotsFromLaunchHome() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugLaunchHome"]
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launch()
        defer { app.terminate() }
        func tap(_ label: String) {
            let button = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 12), label)
            button.tap()
        }
        func capture(_ title: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = title
            image.lifetime = .keepAlways
            add(image)
        }
        tap("新开档")
        tap("掘金")
        tap("选择存档位")
        let first = app.buttons["save-slot-1"]
        XCTAssertTrue(first.waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["save-slot-3"].exists)
        capture("新建生涯选择存档位")
        first.tap()
        app.buttons["confirm-slot"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.buttons["取消"].tap()
        app.buttons["save-slot-2"].tap()
        app.buttons["confirm-slot"].tap()
        XCTAssertTrue(app.staticTexts["新建存档"].waitForNonExistence(timeout: 10))

        app.terminate()
        app.launch()
        let active = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '存档 2 ·'")).firstMatch
        XCTAssertTrue(active.waitForExistence(timeout: 12))
        tap("读档/导入")
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["save-slot-2"].label.contains("掘金"))
        capture("切换生涯存档")
        first.tap()
        let original = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '存档 1 ·'")).firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 10))
    }

    func testClutchTripAndResume() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launchArguments = ["-debugHome"]
        app.launch()
        defer { app.terminate() }
        let open = app.buttons["coach-open"]
        XCTAssertTrue(open.waitForExistence(timeout: 15))
        open.tap()
        let play = app.buttons["coach-next"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        for i in 1...3 {
            play.tap()
            XCTAssertTrue(app.staticTexts["Q\(i)"].waitForExistence(timeout: 30))
        }
        let toggle = app.switches["coach-clutch"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.89, dy: 0.5)).tap()
        XCTAssertTrue(play.label.contains("2:00"))
        play.tap()
        let clock = app.staticTexts["coach-clock"]
        XCTAssertTrue(clock.waitForExistence(timeout: 30))
        XCTAssertEqual(clock.label, "2:00")
        var usedFoul = false
        func step() {
            let attacking = play.label.contains("进攻")
            let option = app.buttons[attacking ? "三分" : "护框"]
            if !option.isHittable { app.swipeUp(velocity: .slow) }
            option.tap()
            XCTAssertTrue(option.isSelected)
            if attacking {
                let quick = app.buttons["抢攻"]
                if !quick.isHittable { app.swipeUp(velocity: .slow) }
                quick.tap()
                XCTAssertTrue(quick.isSelected)
            } else {
                let toggle = app.switches["coach-foul"].firstMatch
                XCTAssertTrue(toggle.waitForExistence(timeout: 5))
                if !toggle.isHittable || toggle.frame.maxY > play.frame.minY {
                    app.swipeUp(velocity: .slow)
                }
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
                XCTAssertEqual(play.label, "执行犯规")
                usedFoul = true
            }
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = attacking ? "关键进攻" : "关键防守"
            image.lifetime = .keepAlways
            add(image)
            let prior = clock.label
            play.tap()
            let changed = NSPredicate(format: "label != %@", prior)
            let update = XCTNSPredicateExpectation(predicate: changed, object: clock)
            XCTAssertEqual(XCTWaiter.wait(for: [update], timeout: 30), .completed)
            let seconds = prior.split(separator: ":").compactMap { Int($0) }
            let left = seconds[0] * 60 + seconds[1] - (attacking ? 5 : 2)
            XCTAssertEqual(clock.label, String(format: "%d:%02d", left / 60, left % 60))
            XCTAssertNotEqual(play.label, "执行犯规")
            let retained = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '拼下前场篮板' OR label CONTAINS '边线发球'")).count > 0
            XCTAssertEqual(play.label.contains("进攻"), retained ? attacking : !attacking)
        }
        step()
        step()
        for _ in 0..<5 where !usedFoul { step() }
        XCTAssertTrue(usedFoul)
        let saved = clock.label
        app.terminate()
        app.launchArguments = ["-debugLaunchHome"]
        app.launch()
        let resume = app.buttons["继续临场执教"]
        XCTAssertTrue(resume.waitForExistence(timeout: 15))
        resume.tap()
        XCTAssertTrue(clock.waitForExistence(timeout: 15))
        XCTAssertEqual(clock.label, saved)
        app.buttons["coach-finish"].tap()
        app.buttons["确认托管"].tap()
        XCTAssertTrue(app.staticTexts["比赛结果"].waitForExistence(timeout: 30))
    }

    func testMinuteAdjustmentAndReplayMoment() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launchArguments = ["-debugHome"]
        app.launch()
        let open = app.buttons["coach-open"]
        XCTAssertTrue(open.waitForExistence(timeout: 20))
        open.tap()
        let play = app.buttons["coach-next"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        play.tap()
        XCTAssertTrue(app.staticTexts["累计战况"].waitForExistence(timeout: 30))
        func reveal(_ element: XCUIElement) {
            for _ in 0..<6 {
                if element.exists && element.isHittable && element.frame.maxY < app.frame.maxY - 90 { break }
                app.swipeUp(velocity: .slow)
            }
            XCTAssertTrue(element.isHittable)
        }
        func capture(_ title: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = title
            shot.lifetime = .keepAlways
            add(shot)
        }
        let rotation = app.buttons["coach-rotation"]
        reveal(rotation)
        rotation.tap()
        let minus = app.buttons["rotation-PG-minus"]
        XCTAssertTrue(minus.waitForExistence(timeout: 8))
        XCTAssertGreaterThanOrEqual(minus.frame.width, 44)
        minus.tap()
        XCTAssertTrue(app.staticTexts["首发 -1 分钟"].waitForExistence(timeout: 5))
        capture("本节轮换")
        app.buttons["rotation-apply"].tap()
        XCTAssertTrue(rotation.waitForExistence(timeout: 8))
        XCTAssertTrue(rotation.label.contains("已调整"))
        play.tap()
        XCTAssertTrue(app.staticTexts["Q2"].waitForExistence(timeout: 30))
        reveal(rotation)
        XCTAssertTrue(rotation.label.contains("默认分配"))
        app.buttons["coach-finish"].tap()
        app.buttons["确认托管"].tap()
        XCTAssertTrue(app.staticTexts["比赛结果"].waitForExistence(timeout: 30))
        let moment = app.buttons["flow-lead"]
        XCTAssertTrue(moment.waitForExistence(timeout: 10), app.debugDescription)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(moment.isHittable)
        let parts = moment.label.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        let clock = try XCTUnwrap(parts.first { $0.count == 5 && $0.contains(":") })
        capture("战报走势")
        moment.tap()
        XCTAssertTrue(app.staticTexts["逐回合回放"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "· " + clock)).firstMatch.exists)
        capture("节点回放")
    }

    func testCourtsideResumeAndFinish() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["BM_TEST_SAVE_ID"] = UUID().uuidString
        app.launchArguments = ["-debugHome"]
        app.launch()
        defer { app.terminate() }
        let open = app.buttons["coach-open"]
        XCTAssertTrue(open.waitForExistence(timeout: 15))
        open.tap()
        let play = app.buttons["coach-next"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        app.buttons["三分"].tap()
        app.buttons["扑外线"].tap()
        app.buttons["提速"].tap()
        XCTAssertTrue(app.buttons["三分"].isSelected)
        XCTAssertGreaterThanOrEqual(play.frame.height, 44)
        XCTAssertLessThanOrEqual(play.frame.maxX, app.frame.maxX - 15)
        func capture(_ title: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = title
            shot.lifetime = .keepAlways
            add(shot)
        }
        capture("战术板")
        play.tap()
        XCTAssertTrue(app.staticTexts["累计战况"].waitForExistence(timeout: 30))
        app.terminate()
        app.launchArguments = ["-debugLaunchHome"]
        app.launch()
        let resume = app.buttons["继续临场执教"]
        XCTAssertTrue(resume.waitForExistence(timeout: 15))
        resume.tap()
        XCTAssertTrue(app.staticTexts["累计战况"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["三分"].isSelected)
        XCTAssertTrue(play.label.contains("第 2 节"))
        capture("首节回顾")
        app.buttons["冲筐"].tap()
        let pressure = app.buttons["coach-pressure"]
        if !pressure.isHittable { app.swipeUp(velocity: .slow) }
        pressure.tap()
        let candidate = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pressure-player-'")).firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout: 10))
        capture("重点盯防")
        let selected = candidate.identifier
        candidate.tap()
        XCTAssertTrue(pressure.waitForExistence(timeout: 8))
        XCTAssertFalse(pressure.label.contains("不指定"))
        play.tap()
        XCTAssertTrue(app.staticTexts["Q2"].waitForExistence(timeout: 30))
        if !pressure.isHittable { app.swipeUp(velocity: .slow) }
        pressure.tap()
        XCTAssertTrue(app.buttons[selected].waitForExistence(timeout: 10))
        app.buttons["pressure-clear"].tap()
        XCTAssertTrue(pressure.waitForExistence(timeout: 8))
        XCTAssertTrue(pressure.label.contains("不指定"))
        app.buttons["coach-finish"].tap()
        app.buttons["确认托管"].tap()
        XCTAssertTrue(app.staticTexts["比赛结果"].waitForExistence(timeout: 30))
        capture("终场战报")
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
            wait(for: [advanced], timeout: 20)
            XCTAssertEqual(anchors.map(\.frame), frames)
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = "直播刷新\(index)"
            image.lifetime = .keepAlways
            add(image)
        }
    }

    func testReplayNextPeriod() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-debugLiveReplay"]
        app.launch()
        defer { app.terminate() }
        let skip = app.buttons["跳至终场 ›"]
        XCTAssertTrue(skip.waitForExistence(timeout: 20))
        skip.tap()
        app.buttons["重播"].tap()
        app.buttons["仅看精彩"].firstMatch.tap()
        app.buttons["Q1"].firstMatch.tap()
        let next = app.buttons["模拟到下一节"]
        for period in 2...4 {
            next.tap()
            XCTAssertTrue(app.staticTexts["Q\(period) · 12:00"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["播放"].exists)
            if period == 2 {
                let image = XCTAttachment(screenshot: app.screenshot())
                image.name = "次节开局"
                image.lifetime = .keepAlways
                add(image)
            }
        }
        skip.tap()
        XCTAssertFalse(next.exists)
        XCTAssertTrue(app.buttons["重播"].exists)
    }

}
