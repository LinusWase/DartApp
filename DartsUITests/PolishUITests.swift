import XCTest

/// The checks of the polish round after Phase 5.
final class PolishUITests: DartsUITestCase {
    /// The polish round after Phase 5: the grouped records, the misses under the board, the Klockan hits,
    /// the Treben visit label, the X01 checkout chips, the handicap summary and the tournament rounds.
    /// Saves screenshots when SCREENSHOT_DIR is set.
    @MainActor
    func testPolishScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        let large = ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil
        if large {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "po"
        func shot(_ name: String) { screenshot(app, "\(prefix)-\(name)") }
        func discard() {
            app.buttons["Leave game"].tap()
            app.buttons["Discard Game"].tap()
            let confirm = app.alerts.buttons["Discard Game"]
            XCTAssertTrue(confirm.appears(within: 3))
            confirm.tap()
            // The list can be scrolled, so the "New Game" header can be off screen.
            XCTAssertTrue(app.navigationBars["Play"].appears(within: 5), "Back on the Play tab")
            // `tapWhenReachable` scrolls only down the list: start the next search at the top.
            for _ in 0..<4 { app.swipeDown() }
        }

        // The profile: the records in groups, the misses under the board.
        app.tabBars.buttons["Players"].tap()
        app.staticTexts["Anna"].firstMatch.tap()
        let games = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'X01 Darts, ' AND NOT label CONTAINS '000'")).firstMatch
        XCTAssertTrue(games.appears(within: 20), "The profile loads")
        shot("1-profile")
        tapWhenReachable(app, app.buttons["profileRecords"])
        XCTAssertTrue(app.navigationBars["Records"].appears(within: 3))
        let averages = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Averages'")).firstMatch
        XCTAssertTrue(averages.appears(within: 3), "The records show in groups")
        shot("2-records")
        app.navigationBars.buttons.firstMatch.tap()
        tapWhenReachable(app, app.buttons["profileBoard"])
        XCTAssertTrue(app.descendants(matching: .any)["dartboard"].appears(within: 3))
        let misses = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Drift'")).firstMatch
        tapWhenReachable(app, misses)
        XCTAssertTrue(misses.exists, "The board shows the misses")
        shot("3-board-misses")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()

        // Klockan: the last visit of each player, with the hits in green.
        app.tabBars.buttons["Play"].tap()
        tapWhenReachable(app, app.staticTexts["Klockan"].firstMatch)
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        tapWhenReachable(app, app.buttons["Start"])
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        // The first player is Anna or Erik (the setup can remember a random order). The first visit: 1, Miss, 2.
        for key in ["1", "Miss", "2", "5"] { app.buttons[key].tap() }
        let lastVisit = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'last visit 1, hit, Miss, 2, hit'")).firstMatch
        XCTAssertTrue(lastVisit.appears(within: 3), "The row shows the hits of the last visit")
        shot("4-klockan")
        discard()

        // Treben: the large number has the label "This Visit".
        tapWhenReachable(app, app.staticTexts["Treben"].firstMatch)
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        tapWhenReachable(app, app.buttons["Start"])
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        for key in ["Triple", "Triple 20", "Miss", "Miss", "20"] { app.buttons[key].tap() }
        shot("5-treben")
        discard()

        // X01: the summary above Start says "Handicap", and the checkout route has a flag.
        tapWhenReachable(app, app.staticTexts["X01"].firstMatch)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.appears(within: 3))
        score101.tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        // At large text the long setup list makes the switch taps unreliable: the other tests cover it.
        if !large {
            let handicap = app.switches["Handicap"].firstMatch
            tapWhenReachable(app, handicap)
            // A tap on the centre of a form switch row does not toggle it: tap the switch at the trailing edge.
            if handicap.value as? String != "1" {
                handicap.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            }
            // Equal start scores are no handicap: give Erik 10 more.
            let erik = app.descendants(matching: .any)["handicap-1"]
            XCTAssertTrue(erik.appears(within: 5))
            erik.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()  // The "+" of the stepper.
            let summary = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '· Handicap'")).firstMatch
            let found = summary.appears(within: 5)
            shot("6-x01-handicap")
            XCTAssertTrue(found, "The summary above Start says Handicap")
            // Turn the handicap off again: the setup remembers it for the other tests.
            tapWhenReachable(app, handicap)
            if handicap.value as? String == "1" {
                handicap.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            }
            XCTAssertTrue(summary.waitForNonExistence(timeout: 3), "No handicap after the switch is off")
        }
        tapWhenReachable(app, app.buttons["Start"])
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        app.buttons["Triple"].tap()
        app.buttons["Triple 20"].tap()
        let route = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', checkout '")).firstMatch
        XCTAssertTrue(route.appears(within: 3), "41 left: the panel shows a checkout")
        shot("7-x01-checkout")
        discard()

        // Tournament with 3 players: no Quarter-Finals.
        tapWhenReachable(app, app.staticTexts["New Tournament"].firstMatch)
        XCTAssertTrue(app.textFields["tournamentName"].appears(within: 3))
        for name in ["Anna", "Erik", "Sara"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        tapWhenReachable(app, app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Final'")).firstMatch)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Quarter-Finals'")).firstMatch.exists,
                       "3 players play no Quarter-Finals")
        shot("8-tournament-setup")
    }
}
