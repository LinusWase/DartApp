import XCTest

/// A smoke test of the main X01 flow. It uses an in-memory store, so it does not touch real data.
/// Set `TEST_RUNNER_SCREENSHOT_DIR` to save screenshots as PNG files.
final class DartsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testPlayX01Flow() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
        app.launch()

        app.tabBars.buttons["Players"].tap()
        for name in ["Anna", "Erik"] {
            app.buttons["Add Player"].firstMatch.tap()
            let field = app.textFields["Name"]
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }
        XCTAssertTrue(app.staticTexts["Erik"].waitForExistence(timeout: 3))
        screenshot(app, "1-players")

        app.tabBars.buttons["Play"].tap()
        app.staticTexts["X01"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.waitForExistence(timeout: 3))
        score101.tap()
        for name in ["Anna", "Erik"] {
            app.buttons["Add \(name)"].tap()
        }
        screenshot(app, "2-setup")
        app.buttons["Start"].tap()

        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Anna"].exists)
        screenshot(app, "3a-checkout-start")
        app.buttons["Triple"].tap()
        app.buttons["Triple 20"].tap()
        screenshot(app, "3b-checkout-after-T20")
        app.buttons["20"].tap()
        screenshot(app, "3-game-first-visit")
        app.buttons["Double"].tap()
        app.buttons["Bull"].tap()
        app.buttons["Bounce-out"].tap()
        screenshot(app, "4-game-second-player")
        app.buttons["Undo"].tap()

        app.buttons["Leave game"].tap()
        app.buttons["Save & Exit"].tap()
        XCTAssertTrue(app.staticTexts["Resume"].waitForExistence(timeout: 3))
        screenshot(app, "5-resume")

        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["In progress"].waitForExistence(timeout: 3))
        screenshot(app, "6-history")
        app.staticTexts["In progress"].tap()
        XCTAssertTrue(app.buttons["Resume Game"].waitForExistence(timeout: 3))
        screenshot(app, "7-history-detail")

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Export Backup"].waitForExistence(timeout: 3))
        screenshot(app, "8-settings")
    }

    @MainActor
    func testOtherModes() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
        app.launch()
        app.tabBars.buttons["Players"].tap()
        for name in ["Anna", "Erik", "Sara"] {
            app.buttons["Add Player"].firstMatch.tap()
            let field = app.textFields["Name"]
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }
        app.tabBars.buttons["Play"].tap()

        let plays: [(mode: String, darts: [String])] = [
            ("Cricket", ["Triple", "Triple 20", "20", "Double", "Double 19", "18", "Miss", "Double", "Bull"]),
            ("Shanghai", ["1", "Double", "Double 1", "Miss", "2", "Triple", "Triple 1"]),
            ("Klockan", ["1", "2", "Miss", "Double", "Double 1", "Miss", "Miss"]),
        ]
        for play in plays {
            app.staticTexts[play.mode].firstMatch.tap()
            for name in ["Anna", "Erik"] {
                let add = app.buttons["Add \(name)"]
                if add.waitForExistence(timeout: 2) { add.tap() }
            }
            app.buttons["Start"].tap()
            XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
            for key in play.darts { app.buttons[key].tap() }
            screenshot(app, "mode-\(play.mode)")
            app.buttons["Leave game"].tap()
            app.buttons["Save & Exit"].tap()
            XCTAssertTrue(app.staticTexts["Resume"].waitForExistence(timeout: 3))
        }
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Cricket · 20 rounds"].waitForExistence(timeout: 3))
        app.staticTexts["Cricket · 20 rounds"].tap()
        XCTAssertTrue(app.buttons["Resume Game"].waitForExistence(timeout: 3))
        screenshot(app, "mode-history-cricket")
    }

    @MainActor
    func testPlayOnRulesAndDelete() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
        app.launch()
        app.tabBars.buttons["Players"].tap()
        for name in ["Anna", "Erik", "Sara"] {
            app.buttons["Add Player"].firstMatch.tap()
            let field = app.textFields["Name"]
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }

        // Rules sheet on the Klockan setup.
        app.tabBars.buttons["Play"].tap()
        app.staticTexts["Klockan"].firstMatch.tap()
        app.buttons["Rules"].tap()
        XCTAssertTrue(app.staticTexts["Equal turns"].waitForExistence(timeout: 3))
        screenshot(app, "po-1-rules")
        app.buttons["Done"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // X01 101 with 3 players: Anna wins, the others play on.
        app.staticTexts["X01"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.waitForExistence(timeout: 3))
        score101.tap()
        for name in ["Anna", "Erik", "Sara"] {
            let add = app.buttons["Add \(name)"]
            XCTAssertTrue(add.waitForExistence(timeout: 2))
            if !add.isHittable { app.swipeUp() }
            add.tap()
        }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        app.buttons["Triple"].tap(); app.buttons["Triple 20"].tap()
        app.buttons["1"].tap()
        app.buttons["Double"].tap(); app.buttons["Double 20"].tap()
        let continueButton = app.buttons["Continue for 2nd place"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 3))
        screenshot(app, "po-2-result")
        continueButton.tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        app.buttons["20"].tap()
        screenshot(app, "po-3-play-on")
        app.buttons["Leave game"].tap()
        let endGame = app.buttons["End Game"]
        XCTAssertTrue(endGame.waitForExistence(timeout: 3), "Leaving during play on asks first")
        endGame.tap()
        XCTAssertTrue(app.staticTexts["New Game"].waitForExistence(timeout: 5), "Back on the Play tab")

        // Delete the game from its History detail.
        app.tabBars.buttons["History"].tap()
        let row = app.staticTexts["101 · Double Out · First to 1 leg"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        app.buttons["Delete"].tap()
        let confirm = app.buttons["Delete Game"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        screenshot(app, "po-4-delete-confirm")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["No Games"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testStatistics() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
        app.launch()
        app.tabBars.buttons["Players"].tap()
        for name in ["Anna", "Erik"] {
            app.buttons["Add Player"].firstMatch.tap()
            let field = app.textFields["Name"]
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }
        // Two X01 games of 101: Anna wins both.
        app.tabBars.buttons["Play"].tap()
        for _ in 0..<2 {
            app.staticTexts["X01"].firstMatch.tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start score'")).firstMatch.tap()
            let score101 = app.buttons["101"].firstMatch
            XCTAssertTrue(score101.waitForExistence(timeout: 3))
            score101.tap()
            for name in ["Anna", "Erik"] {
                let add = app.buttons["Add \(name)"]
                if add.waitForExistence(timeout: 2) { add.tap() }
            }
            app.buttons["Start"].tap()
            XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
            // Anna: T20 1 Miss (40 left). Erik: T20 T20 (bust). Anna: D20.
            for key in ["Triple", "Triple 20", "1", "Miss", "Triple", "Triple 20", "Triple", "Triple 20", "Double", "Double 20"] {
                app.buttons[key].tap()
            }
            let done = app.buttons["Done"]
            XCTAssertTrue(done.waitForExistence(timeout: 3))
            done.tap()
            XCTAssertTrue(app.staticTexts["New Game"].waitForExistence(timeout: 5))
        }
        app.tabBars.buttons["Stats"].tap()
        XCTAssertTrue(app.staticTexts["Segment Distribution"].waitForExistence(timeout: 5))
        screenshot(app, "st-1-all")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Game'")).firstMatch.tap()
        let x01 = app.buttons["X01 (all)"].firstMatch
        XCTAssertTrue(x01.waitForExistence(timeout: 3))
        x01.tap()
        XCTAssertTrue(app.staticTexts["3-Dart Average"].waitForExistence(timeout: 5))
        screenshot(app, "st-2-x01")
        app.swipeUp()
        screenshot(app, "st-3-charts")
        app.swipeUp()
        app.buttons["Visit Combinations"].tap()
        XCTAssertTrue(app.staticTexts["Exact order"].waitForExistence(timeout: 3))
        screenshot(app, "st-4-combinations")

        app.tabBars.buttons["Players"].tap()
        app.staticTexts["Anna"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 3))
        screenshot(app, "st-5-player")
    }

    /// Screenshots of the main screens with sample data, for the visual and accessibility review.
    /// Set `TEST_RUNNER_SCREENSHOT_PREFIX` and the simulator appearance before the run.
    @MainActor
    func testReviewScreenshots() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "rv"

        screenshot(app, "\(prefix)-1-play")
        app.staticTexts["X01"].firstMatch.tap()
        screenshot(app, "\(prefix)-2-setup")
        for name in ["Anna", "Erik", "Sara"] {
            let add = app.buttons["Add \(name)"]
            var tries = 0
            while !(add.exists && add.isHittable), tries < 6 {
                app.swipeUp()
                tries += 1
            }
            add.tap()
        }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for key in ["Triple", "Triple 20", "20", "5"] { app.buttons[key].tap() }
        screenshot(app, "\(prefix)-3-game")
        app.buttons["Leave game"].tap()
        app.buttons["Discard Game"].tap()
        let discard = app.buttons["Discard"]
        XCTAssertTrue(discard.waitForExistence(timeout: 3))
        discard.tap()
        XCTAssertTrue(app.staticTexts["New Game"].waitForExistence(timeout: 5), "Back on the Play tab")

        app.tabBars.buttons["Stats"].tap()
        sleep(3)
        screenshot(app, "\(prefix)-4-stats")
        app.swipeUp()
        screenshot(app, "\(prefix)-5-stats-charts")
        app.tabBars.buttons["History"].tap()
        screenshot(app, "\(prefix)-6-history")
        app.tabBars.buttons["Players"].tap()
        screenshot(app, "\(prefix)-7-players")
    }

    /// The legacy parts of the Stats tab and Settings, with sample data.
    @MainActor
    func testLegacyStatsScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        app.launch()
        app.tabBars.buttons["Stats"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Game'")).firstMatch.tap()
        let x01 = app.buttons["X01 (all)"].firstMatch
        XCTAssertTrue(x01.waitForExistence(timeout: 3))
        x01.tap()
        XCTAssertTrue(app.switches["Include old app stats"].waitForExistence(timeout: 5))
        sleep(2)
        screenshot(app, "lg-1-stats")
        app.swipeUp()
        screenshot(app, "lg-2-stats-more")
        app.swipeUp()
        app.swipeUp()
        let leaderboard = app.buttons["Leaderboard"]
        XCTAssertTrue(leaderboard.waitForExistence(timeout: 3))
        leaderboard.tap()
        XCTAssertTrue(app.staticTexts["Matches"].waitForExistence(timeout: 3))
        screenshot(app, "lg-3-leaderboard")
        let sort = app.buttons["Sort Averages by First-9 Average"]
        var tries = 0
        while !(sort.exists && sort.isHittable), tries < 5 { app.swipeUp(); tries += 1 }
        sort.tap()
        screenshot(app, "lg-3b-sorted")

        app.tabBars.buttons["Settings"].tap()
        app.swipeUp()
        let remove = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove Old App Stats'")).firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 3))
        screenshot(app, "lg-4-settings")
        remove.tap()
        XCTAssertTrue(app.buttons["Remove All Old App Stats"].waitForExistence(timeout: 3))
        screenshot(app, "lg-5-list")
    }

    @MainActor
    private func screenshot(_ app: XCUIApplication, _ name: String) {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
