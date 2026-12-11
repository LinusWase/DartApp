import XCTest

/// The Klockan rows, the Colours mode, the Random mode and the Scoring card.
final class NewModeUITests: DartsUITestCase {
    /// The Klockan rows in each turn, the Colours mode, the Random mode and the Scoring card of the Stats tab.
    /// Saves screenshots when SCREENSHOT_DIR is set.
    @MainActor
    func testNewModeScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "nm"
        func shot(_ name: String) { screenshot(app, "\(prefix)-\(name)") }
        func start(_ mode: String) {
            tapWhenReachable(app, app.staticTexts[mode].firstMatch)
            for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
            tapWhenReachable(app, app.buttons["Start"])
        }
        func discard() {
            app.buttons["Leave game"].tap()
            app.buttons["Discard Game"].tap()
            let confirm = app.alerts.buttons["Discard Game"]
            XCTAssertTrue(confirm.appears(within: 3))
            confirm.tap()
            XCTAssertTrue(app.navigationBars["Play"].appears(within: 5), "Back on the Play tab")
            for _ in 0..<4 { app.swipeDown() }
        }

        // Klockan: the rows keep their size when the turn changes, and the dart count stays.
        start("Klockan")
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        shot("1-klockan-first")
        for key in ["1", "2", "3"] { app.buttons[key].tap() }
        shot("2-klockan-second")
        // Many visits: two-digit targets and Bull are the widest.
        // Erik misses, the first player hits 4, 5, 6 … 20 in visits of 3, then the target is Bull after 21 darts.
        var number = 4
        while number <= 20 {
            for _ in 0..<3 { app.buttons["Miss"].tap() }
            for _ in 0..<3 {
                app.buttons[number <= 20 ? "\(number)" : "Miss"].tap()
                number += 1
            }
        }
        let count = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'target Bull, 21 darts'")).firstMatch
        XCTAssertTrue(count.appears(within: 3), "The row of the first player shows target Bull and 21 darts")
        shot("3-klockan-bull")
        discard()

        // Colours: the colour of the round above the pad.
        start("Colours")
        let banner = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Colour '")).firstMatch
        XCTAssertTrue(banner.appears(within: 3), "The colour banner shows")
        for key in ["Double", "Double 20", "19", "Triple", "Triple 19", "Miss", "Miss", "Outer bull"] { app.buttons[key].tap() }
        shot("4-colours")
        discard()

        // Random: Start shows the drawn game, Play starts it.
        tapWhenReachable(app, app.staticTexts["Random"].firstMatch)
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        shot("5-random-setup")
        tapWhenReachable(app, app.buttons["Start"])
        let play = app.buttons["randomPlay"]
        XCTAssertTrue(play.appears(within: 3), "The drawn game shows")
        shot("6-random-reveal")
        play.tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 5), "The drawn game starts")
        shot("7-random-game")
        discard()

        // Stats: 60+, 100+, 140+ and 180 of each player.
        app.tabBars.buttons["Stats"].tap()
        selectStatsGameType(app, "X01 (all)")
        let scoring = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Scoring'")).firstMatch
        XCTAssertTrue(scoring.appears(within: 20), "The Scoring card shows")
        tapWhenReachable(app, scoring)
        shot("8-stats-scoring")
    }
}
