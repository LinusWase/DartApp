import XCTest

/// The Stats tab, the old-app stats, the insights and the session summary.
final class StatsUITests: DartsUITestCase {
    @MainActor
    func testStatistics() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
        app.launch()
        app.tabBars.buttons["Players"].tap()
        for name in ["Anna", "Erik"] {
            app.buttons["Add Player"].firstMatch.tap()
            let field = app.textFields["Name"]
            XCTAssertTrue(field.appears(within: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }
        // Two X01 games of 101: Anna wins both.
        app.tabBars.buttons["Play"].tap()
        for _ in 0..<2 {
            app.staticTexts["X01"].firstMatch.tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
            let score101 = app.buttons["101"].firstMatch
            XCTAssertTrue(score101.appears(within: 3))
            score101.tap()
            for name in ["Anna", "Erik"] {
                let add = app.buttons["Add \(name)"]
                if add.appears(within: 2) { add.tap() }
            }
            app.buttons["Start"].tap()
            XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
            // Anna: T20 1 Miss (40 left). Erik: T20 T20 (bust). Anna: D20.
            for key in ["Triple", "Triple 20", "1", "Miss", "Triple", "Triple 20", "Triple", "Triple 20", "Double", "Double 20"] {
                app.buttons[key].tap()
            }
            let done = app.buttons["Done"]
            XCTAssertTrue(done.appears(within: 3))
            done.tap()
            XCTAssertTrue(app.staticTexts["New Game"].appears(within: 5))
        }
        app.tabBars.buttons["Stats"].tap()
        XCTAssertTrue(app.staticTexts["Segment Distribution"].appears(within: 5))
        screenshot(app, "st-1-all")
        selectStatsGameType(app, "X01 (all)")
        XCTAssertTrue(app.staticTexts["3-Dart Average"].appears(within: 5))
        screenshot(app, "st-2-x01")
        app.swipeUp()
        screenshot(app, "st-3-charts")
        app.swipeUp()
        app.buttons["Visit Combinations"].tap()
        XCTAssertTrue(app.staticTexts["Exact Order"].appears(within: 3))
        screenshot(app, "st-4-combinations")

        app.tabBars.buttons["Players"].tap()
        app.staticTexts["Anna"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Edit"].appears(within: 3))
        screenshot(app, "st-5-player")
    }

    /// The legacy parts of the Stats tab and Settings, with sample data.
    @MainActor
    func testLegacyStatsScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        app.launch()
        app.tabBars.buttons["Stats"].tap()
        selectStatsGameType(app, "X01 (all)")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Old App Stats'")).firstMatch.appears(within: 5))
        pauseForScreenshot(2)
        screenshot(app, "lg-1-stats")
        app.swipeUp()
        screenshot(app, "lg-2-stats-more")
        app.swipeUp()
        app.swipeUp()
        let leaderboard = app.buttons["Leaderboard"]
        XCTAssertTrue(leaderboard.appears(within: 3))
        leaderboard.tap()
        XCTAssertTrue(app.staticTexts["Games"].firstMatch.appears(within: 3))
        screenshot(app, "lg-3-leaderboard")
        let sort = app.buttons["Sort Averages by First-9 Average"]
        var tries = 0
        while !(sort.exists && sort.isHittable), tries < 5 { app.swipeUp(); tries += 1 }
        sort.tap()
        screenshot(app, "lg-3b-sorted")

        app.tabBars.buttons["Settings"].tap()
        app.swipeUp()
        let remove = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove Old App Stats'")).firstMatch
        XCTAssertTrue(remove.appears(within: 3))
        screenshot(app, "lg-4-settings")
        remove.tap()
        XCTAssertTrue(app.buttons["Remove All Old App Stats"].appears(within: 3))
        screenshot(app, "lg-5-list")
    }

    /// Phase 2: the insights and the aiming advice on the player profile, a detail sheet, the advanced statistics
    /// and the session summary in History.
    @MainActor
    func testInsightsAndSessionSummary() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "in"

        app.tabBars.buttons["Players"].tap()
        app.staticTexts["Anna"].firstMatch.tap()
        let games = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'X01 Darts, ' AND NOT label CONTAINS '000'")).firstMatch
        XCTAssertTrue(games.appears(within: 20), "The profile loads")
        // The insights follow the key numbers: a slow drag moves them to the middle of the screen.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        pauseForScreenshot(1)
        screenshot(app, "\(prefix)-1-profile-insights")
        let advice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'advice.'")).firstMatch
        tapWhenReachable(app, advice)
        if app.navigationBars["Details"].appears(within: 3) {
            screenshot(app, "\(prefix)-2-advice-detail")
            // At large text the numbers are below the fold of the sheet.
            let confidence = app.staticTexts["Confidence"].firstMatch
            if !confidence.exists { app.swipeUp() }
            XCTAssertTrue(confidence.appears(within: 3), "The detail shows the confidence")
            app.buttons["Done"].tap()
        } else {
            XCTFail("The sample data gives no insight and no advice for Anna")
        }

        tapWhenReachable(app, app.buttons["statsAdvanced"])
        XCTAssertTrue(app.navigationBars["Advanced X01"].appears(within: 5), "The advanced statistics open")
        screenshot(app, "\(prefix)-3-advanced")
        app.navigationBars.buttons.firstMatch.tap()

        app.tabBars.buttons["History"].tap()
        let summary = app.buttons["sessionSummary"].firstMatch
        XCTAssertTrue(summary.appears(within: 5))
        summary.tap()
        XCTAssertTrue(app.staticTexts["Games"].firstMatch.appears(within: 20), "The session summary loads")
        screenshot(app, "\(prefix)-4-session-summary")
        app.swipeUp()
        screenshot(app, "\(prefix)-5-session-summary-more")
    }
}
