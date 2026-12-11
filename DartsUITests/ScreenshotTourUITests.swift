import XCTest

/// Screenshot tours of the main screens with sample data, for the visual and UX reviews.
/// The tours run only when `TEST_RUNNER_SCREENSHOT_DIR` is set. A normal test run skips them.
final class ScreenshotTourUITests: DartsUITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        try XCTSkipIf(ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] == nil,
                      "The screenshot tours run only when TEST_RUNNER_SCREENSHOT_DIR is set.")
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
        for name in ["Anna", "Erik", "Sara"] { tapWhenReachable(app, app.buttons["Add \(name)"]) }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        for key in ["Triple", "Triple 20", "20", "5"] { app.buttons[key].tap() }
        screenshot(app, "\(prefix)-3-game")
        app.buttons["Leave game"].tap()
        app.buttons["Discard Game"].tap()
        let discard = app.alerts.buttons["Discard Game"]
        XCTAssertTrue(discard.appears(within: 3))
        discard.tap()
        XCTAssertTrue(app.staticTexts["New Game"].appears(within: 5), "Back on the Play tab")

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

    /// A tour of every screen with sample data, for the UX audit (`docs/UX_AUDIT.md`).
    /// Set the simulator appearance before the run. `LARGE_TEXT` sets the largest accessibility size.
    /// The tour does not fail when a control is not reachable (for example at large text sizes):
    /// it skips that step and continues, so that the other screenshots still save.
    @MainActor
    func testUXAuditTour() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "ux"
        func shot(_ name: String) { screenshot(app, "\(prefix)-\(name)") }
        func back() {
            let button = app.navigationBars.buttons.element(boundBy: 0)
            if button.appears(within: 2) { button.tap() }
        }

        // Play tab and X01 setup.
        shot("01-play")
        tapWhenReachable(app, app.staticTexts["X01"].firstMatch)
        shot("02-setup-x01")
        tapWhenReachable(app, app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch)
        tapWhenReachable(app, app.buttons["101"].firstMatch)
        tapWhenReachable(app, app.buttons["Rules"])
        shot("03-rules")
        tapWhenReachable(app, app.buttons["Done"])
        for name in ["Anna", "Erik", "Sara"] { tapWhenReachable(app, app.buttons["Add \(name)"]) }
        shot("04-setup-x01-players")
        tapWhenReachable(app, app.buttons["Start"])

        // X01 game: start, DOUBLE active, bust, checkout, leave dialog.
        guard app.buttons["Miss"].appears(within: 5) else { return }
        shot("05-x01-start")
        app.buttons["Double"].tap()
        shot("06-x01-double-active")
        app.buttons["Double 20"].tap()
        app.buttons["Triple"].tap()
        app.buttons["Triple 20"].tap()          // Anna: 101 − 40 − 60 = 1 left: bust.
        shot("07-x01-bust")
        app.buttons["Triple"].tap()
        app.buttons["Triple 20"].tap()          // Erik: 41 left, checkout.
        shot("08-x01-checkout")
        app.buttons["Leave game"].tap()
        shot("09-x01-leave-dialog")
        tapWhenReachable(app, app.buttons["Save & Exit"])
        _ = app.staticTexts["Resume"].appears(within: 5)
        shot("10-play-resume")

        // Resume and finish: result screen.
        tapWhenReachable(app, app.buttons.matching(NSPredicate(format: "label CONTAINS '101'")).firstMatch)
        if app.buttons["Miss"].appears(within: 5) {
            app.buttons["1"].tap()
            app.buttons["Double"].tap()
            app.buttons["Double 20"].tap()
            // With 3 players, the result offers play on: "End Game" closes it.
            _ = app.buttons["End Game"].appears(within: 3)
            shot("11-x01-result")
            tapWhenReachable(app, app.buttons["End Game"])
        }

        // The other modes: setup, a few darts, discard.
        let plays: [(mode: String, darts: [String])] = [
            ("Cricket", ["Triple", "Triple 20", "20", "Double", "Double 19", "18", "Miss"]),
            ("Shanghai", ["1", "Double", "Double 1", "Miss", "2"]),
            ("Klockan", ["1", "2", "Miss", "Double", "Double 1"]),
        ]
        for (index, play) in plays.enumerated() {
            _ = app.staticTexts["New Game"].appears(within: 5)
            tapWhenReachable(app, app.staticTexts[play.mode].firstMatch)
            for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 1) }
            shot("\(12 + index * 2)-setup-\(play.mode.lowercased())")
            tapWhenReachable(app, app.buttons["Start"])
            guard app.buttons["Miss"].appears(within: 5) else { continue }
            for key in play.darts { app.buttons[key].tap() }
            shot("\(13 + index * 2)-game-\(play.mode.lowercased())")
            app.buttons["Leave game"].tap()
            tapWhenReachable(app, app.buttons["Discard Game"])
            if index == 0 { shot("18-discard-alert") }
            tapWhenReachable(app, app.alerts.buttons["Discard Game"])
        }

        // History.
        _ = app.staticTexts["New Game"].appears(within: 5)
        app.tabBars.buttons["History"].tap()
        shot("19-history")
        tapWhenReachable(app, app.cells.element(boundBy: 0))
        shot("20-history-detail")
        app.swipeUp()
        shot("21-history-detail-visits")
        back()

        // Players.
        app.tabBars.buttons["Players"].tap()
        shot("22-players")
        tapWhenReachable(app, app.staticTexts["Anna"].firstMatch)
        sleep(2)
        shot("23-player-stats")
        tapWhenReachable(app, app.buttons["Edit"])
        shot("24-player-editor")
        tapWhenReachable(app, app.buttons["Cancel"])
        back()

        // Stats.
        app.tabBars.buttons["Stats"].tap()
        sleep(3)
        shot("25-stats-all")
        tapWhenReachable(app, app.buttons["Filters"])
        shot("25b-stats-filters")
        tapWhenReachable(app, app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Game'")).firstMatch)
        tapWhenReachable(app, app.buttons["X01 (all)"].firstMatch)
        tapWhenReachable(app, app.buttons["Done"])
        sleep(2)
        shot("26-stats-x01")
        app.swipeUp()
        shot("27-stats-x01-charts")
        app.swipeUp()
        shot("28-stats-x01-more")
        for (number, link) in [(29, "All Statistics"), (30, "Double Hit Rates"), (31, "Segments"),
                               (32, "Visit Combinations"), (33, "Leaderboard")] {
            tapWhenReachable(app, app.buttons[link])
            sleep(1)
            shot("\(number)-stats-\(link.lowercased().replacingOccurrences(of: " ", with: "-"))")
            back()
        }
        app.swipeDown()
        app.swipeDown()
        tapWhenReachable(app, app.buttons["Filters"])
        tapWhenReachable(app, app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Players'")).firstMatch)
        shot("34-stats-player-selection")
        back()
        tapWhenReachable(app, app.buttons["Done"])

        // Settings.
        app.tabBars.buttons["Settings"].tap()
        shot("35-settings")
        app.swipeUp()
        shot("36-settings-bottom")
    }
}
