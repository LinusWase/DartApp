import XCTest

/// The Train section of the Play tab.
final class TrainingUITests: DartsUITestCase {
    /// The Train section of the Play tab with sample data: each training (setup, play, result) and the history.
    @MainActor
    func testTraining() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "tr"
        func shot(_ name: String) { screenshot(app, "\(prefix)-\(name)") }
        func open(_ title: String) {
            XCTAssertTrue(app.navigationBars["Play"].appears(within: 5))
            // The list can stay scrolled down (for example after Training History): scroll up to the row.
            for _ in 0..<8 where !app.staticTexts[title].firstMatch.appears(within: 0.5) { app.swipeDown() }
            for _ in 0..<2 where !app.navigationBars[title].exists {
                tapWhenReachable(app, app.staticTexts[title].firstMatch)
                _ = app.navigationBars[title].appears(within: 3)
            }
            if !app.navigationBars[title].appears(within: 5) { shot("fail-\(title)") }
            XCTAssertTrue(app.navigationBars[title].exists, "\(title) opens")
        }
        func discard() {
            app.buttons["Leave game"].tap()
            app.buttons["Discard Game"].firstMatch.tap()
            let confirm = app.alerts.buttons["Discard Game"]
            XCTAssertTrue(confirm.appears(within: 3))
            confirm.tap()
            // The Play screen also exists under the game cover: wait until the pad is gone.
            let pad = app.buttons["Miss"]
            for _ in 0..<2 where !pad.waitForNonExistence(timeout: 3) {
                if confirm.exists { confirm.tap() }
            }
            XCTAssertFalse(pad.exists, "The game closes")
        }
        /// Taps a key until the result screen shows (at most `limit` darts).
        func throwUntil(_ key: String, result: String, limit: Int) {
            for _ in 0..<limit where !app.staticTexts[result].exists {
                if app.buttons[key].exists { app.buttons[key].tap() }
            }
            XCTAssertTrue(app.staticTexts[result].appears(within: 5), "\(result) shows")
        }

        app.tabBars.buttons["Play"].tap()
        tapWhenReachable(app, app.staticTexts["Training History"].firstMatch, timeout: 5)
        XCTAssertTrue(app.navigationBars["Training History"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["Personal Bests"].appears(within: 20), "The history loads")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Play"].appears(within: 3))
        pauseForScreenshot(1)
        shot("1-play-train")

        // B1 Daily challenge: all darts, then the result with "Again".
        open("Daily Challenge")
        XCTAssertTrue(app.staticTexts["Your best today"].appears(within: 3))
        pauseForScreenshot(1)
        shot("2-daily-setup")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        for key in ["Double", "Double 1", "Miss", "2"] { app.buttons[key].tap() }
        shot("3-daily-play")
        throwUntil("Miss", result: "Training Complete", limit: 30)
        XCTAssertTrue(app.buttons["Again"].exists)
        pauseForScreenshot(1)
        shot("4-daily-result")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Play"].appears(within: 5))

        // B2 Target practice: one target.
        open("Target Practice")
        pauseForScreenshot(2)
        shot("5-practice-setup")
        app.buttons["One Target"].tap()
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        for key in ["Double", "Double 20", "20", "Miss"] { app.buttons[key].tap() }
        shot("6-practice-play")
        discard()

        // B3 Checkout trainer.
        open("Checkout Trainer")
        pauseForScreenshot(1)
        shot("7-checkout-setup")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        for _ in 0..<9 { app.buttons["Miss"].tap() }
        app.buttons["Miss"].tap()
        shot("8-checkout-play")
        throwUntil("Miss", result: "Training Complete", limit: 90)
        shot("9-checkout-result")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Play"].appears(within: 5))

        // B4 Beat your average: 10 visits of 60.
        open("Beat Your Average")
        let target = app.textFields["targetAverage"]
        XCTAssertTrue(target.appears(within: 3))
        sleep(2)
        shot("10-beat-setup")
        if (target.value as? String ?? "").isEmpty {
            target.tap()
            target.typeText("50")
        }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        for _ in 0..<6 { app.buttons["20"].tap() }
        shot("11-beat-play")
        for _ in 0..<24 { app.buttons["20"].tap() }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Target'")).firstMatch
            .appears(within: 5))
        shot("12-beat-result")
        app.buttons["Done"].tap()

        // B5 Three-dart challenge.
        open("Three-Dart Challenge")
        pauseForScreenshot(1)
        shot("13-three-dart-setup")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        for key in ["20", "Triple", "Triple 19", "Miss"] { app.buttons[key].tap() }
        shot("14-three-dart-play")
        discard()

        // The history with the daily challenge and the bests.
        open("Training History")
        // At large text, the daily challenges can be below the screen: wait for the first section.
        XCTAssertTrue(app.staticTexts["Personal Bests"].appears(within: 20))
        pauseForScreenshot(1)
        shot("15-history")

        // The History tab marks training games.
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Training"].firstMatch.appears(within: 5))
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Daily Challenge'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Visits"].appears(within: 5))
        shot("16-history-detail")
    }
}
