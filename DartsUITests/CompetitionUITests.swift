import XCTest

/// The handicap, King of the Hill, tournaments and the X01 scoreboard cards.
final class CompetitionUITests: DartsUITestCase {
    /// The handicap setup (C2) and a King of the Hill game (C3), for the review screenshots.
    @MainActor
    func testCompetitionScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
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
        app.tabBars.buttons["Play"].tap()
        app.staticTexts["X01"].firstMatch.tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"]) }
        let handicap = app.switches["Handicap"].firstMatch
        tapWhenReachable(app, handicap)
        XCTAssertTrue(handicap.appears(within: 3))
        // A tap on the centre of a form switch row does not toggle it: tap the switch at the trailing edge.
        if handicap.value as? String != "1" {
            handicap.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["handicap-0"].appears(within: 3))
        screenshot(app, "cp-1-handicap")
        // The switch is remembered: turn it off again, so that the other tests start without a handicap.
        handicap.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertTrue(app.descendants(matching: .any)["handicap-0"].waitForNonExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()

        tapWhenReachable(app, app.staticTexts["Treben"].firstMatch)
        app.buttons["King of the Hill"].tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        tapWhenReachable(app, app.buttons["Start"])
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        // Anna scores 60, Erik 61: Erik takes the hill.
        for key in ["Triple", "Triple 20", "Miss", "Miss", "Triple", "Triple 20", "1", "Miss"] { app.buttons[key].tap() }
        let point = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '+1 point'")).firstMatch
        XCTAssertTrue(point.appears(within: 3))
        screenshot(app, "cp-2-hill")
        app.buttons["Leave game"].tap()
        app.buttons["Save & Exit"].tap()
    }

    /// A knockout tournament of 3 players (C5): a bye for seed 1, the semi-final, the final and the champion.
    @MainActor
    func testTournament() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        app.tabBars.buttons["Players"].tap()
        for name in ["Anna", "Erik", "Sara"] {
            app.buttons["Add Player"].firstMatch.tap()
            let field = app.textFields["Name"]
            XCTAssertTrue(field.appears(within: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }
        app.tabBars.buttons["Play"].tap()
        tapWhenReachable(app, app.staticTexts["New Tournament"].firstMatch)
        let name = app.textFields["tournamentName"]
        XCTAssertTrue(name.appears(within: 3))
        name.tap()
        name.typeText("Friday Cup\n")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.appears(within: 3))
        score101.tap()
        // Seeds: Anna 1, Erik 2, Sara 3. The setup defaults: semi-finals first to 2 legs, final first to 3 legs.
        for player in ["Anna", "Erik", "Sara"] { tapWhenReachable(app, app.buttons["Add \(player)"]) }
        screenshot(app, "tn-0-setup")
        app.buttons["Start"].tap()

        // Anna has a bye. The next game is Erik vs Sara.
        XCTAssertTrue(app.staticTexts["Erik vs Sara"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["Bye"].exists)
        // At large text the Final is below the fold, and the list makes its rows only when they show.
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] == nil {
            XCTAssertTrue(app.staticTexts["Winner of Erik vs Sara"].exists)
        }
        screenshot(app, "tn-1-bracket")
        app.buttons["startMatch"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        let checkout = ["Triple", "Triple 20", "1", "Double", "Double 20"]
        // Leg 1: Erik T20 1 D20. Leg 2: Sara starts and misses, Erik checks out.
        for key in checkout { app.buttons[key].tap() }
        for _ in 0..<3 { app.buttons["Miss"].tap() }
        for key in checkout { app.buttons[key].tap() }
        XCTAssertTrue(app.buttons["Rematch"].exists == false, "A tournament match has no rematch")
        app.buttons["Done"].tap()

        // The final: Anna v Erik, first to 3 legs. Anna wins 3-0.
        XCTAssertTrue(app.staticTexts["Anna vs Erik"].appears(within: 5))
        app.buttons["startMatch"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        for key in checkout { app.buttons[key].tap() }              // Leg 1: Anna starts.
        for _ in 0..<3 { app.buttons["Miss"].tap() }                 // Leg 2: Erik starts and misses.
        for key in checkout { app.buttons[key].tap() }
        for key in checkout { app.buttons[key].tap() }              // Leg 3: Anna starts.
        app.buttons["Done"].tap()

        XCTAssertTrue(app.staticTexts["Champion"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["Anna"].exists)
        screenshot(app, "tn-2-champion")

        // History lists the completed tournament.
        app.tabBars.buttons["History"].tap()
        app.buttons["Tournaments"].tap()
        XCTAssertTrue(app.staticTexts["Champion: Anna"].appears(within: 3))
    }

    /// The X01 scoreboard cards with 2 and 4 players (seeded game, `-uiTestingScoreboardGame`): darts with D and T,
    /// a bust, one player far above and one far below the all-time average.
    @MainActor
    func testScoreboardScreens() throws {
        let large = ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "sb"
        for count in [2, 3, 4] {
            let app = XCUIApplication()
            app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData", "-uiTestingScoreboardGame", "\(count)"]
            if large {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
            }
            app.launch()
            app.tabBars.buttons["Play"].tap()
            let resume = app.buttons.matching(NSPredicate(format: "label CONTAINS '25 legs'")).firstMatch
            XCTAssertTrue(resume.appears(within: 10), "The seeded game is in Resume")
            resume.tap()
            XCTAssertTrue(app.buttons["Miss"].appears(within: 5))
            // The all-time averages load in the background. Anna is far above her average, Erik far below.
            let above = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH 'Anna' AND label CONTAINS 'above your all-time average'"))
                .firstMatch
            let below = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH 'Erik' AND label CONTAINS 'below your all-time average'"))
                .firstMatch
            XCTAssertTrue(above.appears(within: 20), "Anna's average is above the all-time average")
            XCTAssertTrue(below.appears(within: 5), "Erik's average is below the all-time average")
            screenshot(app, "\(prefix)-\(count)p")
            app.terminate()
        }
    }
}
