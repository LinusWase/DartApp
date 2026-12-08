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
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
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
            // Anna scores 60, Erik 3: Erik loses a life.
            ("Treben", ["Triple", "Triple 20", "Miss", "Miss", "1", "1", "1"]),
        ]
        for play in plays {
            tapWhenReachable(app, app.staticTexts[play.mode].firstMatch)
            // The setup remembers the variant: another test can leave King of the Hill selected.
            if play.mode == "Treben", app.buttons["Lives"].waitForExistence(timeout: 2) { app.buttons["Lives"].tap() }
            for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
            tapWhenReachable(app, app.buttons["Start"])
            XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
            for key in play.darts { app.buttons[key].tap() }
            if play.mode == "Treben" {
                let lostLife = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label CONTAINS 'Last 3 · Lost a life'")).firstMatch
                XCTAssertTrue(lostLife.waitForExistence(timeout: 3))
            }
            screenshot(app, "mode-\(play.mode)")
            app.buttons["Leave game"].tap()
            app.buttons["Save & Exit"].tap()
            // The list can be scrolled down, so the "Resume" header can be off screen. Check the Play screen.
            XCTAssertTrue(app.navigationBars["Play"].waitForExistence(timeout: 3))
        }
        app.swipeDown()
        XCTAssertTrue(app.staticTexts["Resume"].waitForExistence(timeout: 3))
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
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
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
        let continueButton = app.buttons["Continue for 2nd Place"]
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
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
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
        selectStatsGameType(app, "X01 (all)")
        XCTAssertTrue(app.staticTexts["3-Dart Average"].waitForExistence(timeout: 5))
        screenshot(app, "st-2-x01")
        app.swipeUp()
        screenshot(app, "st-3-charts")
        app.swipeUp()
        app.buttons["Visit Combinations"].tap()
        XCTAssertTrue(app.staticTexts["Exact Order"].waitForExistence(timeout: 3))
        screenshot(app, "st-4-combinations")

        app.tabBars.buttons["Players"].tap()
        app.staticTexts["Anna"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 3))
        screenshot(app, "st-5-player")
    }

    /// Rematch from the result screen and from the Play tab: same game, the next player starts.
    @MainActor
    func testRematch() throws {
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
        app.tabBars.buttons["Play"].tap()
        app.staticTexts["X01"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.waitForExistence(timeout: 3))
        score101.tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"]) }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        // Anna: T20 1 D20 = 101.
        for key in ["Triple", "Triple 20", "1", "Double", "Double 20"] { app.buttons[key].tap() }

        let rematch = app.buttons["Rematch"]
        XCTAssertTrue(rematch.waitForExistence(timeout: 3))
        rematch.tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3), "The rematch starts at once")
        XCTAssertTrue(app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Erik, 101 remaining'"))
            .firstMatch.waitForExistence(timeout: 3), "Erik starts the rematch")
        app.buttons["Leave game"].tap()
        app.buttons["Save & Exit"].tap()

        // The Play tab offers a rematch of the last completed game.
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rematch'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        screenshot(app, "rm-1-play")
    }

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
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }
        app.tabBars.buttons["Play"].tap()
        app.staticTexts["X01"].firstMatch.tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"]) }
        let handicap = app.switches["Handicap"].firstMatch
        tapWhenReachable(app, handicap)
        XCTAssertTrue(handicap.waitForExistence(timeout: 3))
        // A tap on the centre of a form switch row does not toggle it: tap the switch at the trailing edge.
        if handicap.value as? String != "1" {
            handicap.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["handicap-0"].waitForExistence(timeout: 3))
        screenshot(app, "cp-1-handicap")
        // The switch is remembered: turn it off again, so that the other tests start without a handicap.
        handicap.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertFalse(app.descendants(matching: .any)["handicap-0"].waitForExistence(timeout: 1))
        app.navigationBars.buttons.firstMatch.tap()

        tapWhenReachable(app, app.staticTexts["Treben"].firstMatch)
        app.buttons["King of the Hill"].tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        tapWhenReachable(app, app.buttons["Start"])
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        // Anna scores 60, Erik 61: Erik takes the hill.
        for key in ["Triple", "Triple 20", "Miss", "Miss", "Triple", "Triple 20", "1", "Miss"] { app.buttons[key].tap() }
        let point = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '+1 point'")).firstMatch
        XCTAssertTrue(point.waitForExistence(timeout: 3))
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
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }
        app.tabBars.buttons["Play"].tap()
        tapWhenReachable(app, app.staticTexts["New Tournament"].firstMatch)
        let name = app.textFields["tournamentName"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("Friday Cup\n")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.waitForExistence(timeout: 3))
        score101.tap()
        // Seeds: Anna 1, Erik 2, Sara 3. The setup defaults: semi-finals first to 2 legs, final first to 3 legs.
        for player in ["Anna", "Erik", "Sara"] { tapWhenReachable(app, app.buttons["Add \(player)"]) }
        screenshot(app, "tn-0-setup")
        app.buttons["Start"].tap()

        // Anna has a bye. The next game is Erik vs Sara.
        XCTAssertTrue(app.staticTexts["Erik vs Sara"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Bye"].exists)
        // At large text the Final is below the fold, and the list makes its rows only when they show.
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] == nil {
            XCTAssertTrue(app.staticTexts["Winner of Erik vs Sara"].exists)
        }
        screenshot(app, "tn-1-bracket")
        app.buttons["startMatch"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        let checkout = ["Triple", "Triple 20", "1", "Double", "Double 20"]
        // Leg 1: Erik T20 1 D20. Leg 2: Sara starts and misses, Erik checks out.
        for key in checkout { app.buttons[key].tap() }
        for _ in 0..<3 { app.buttons["Miss"].tap() }
        for key in checkout { app.buttons[key].tap() }
        XCTAssertTrue(app.buttons["Rematch"].exists == false, "A tournament match has no rematch")
        app.buttons["Done"].tap()

        // The final: Anna v Erik, first to 3 legs. Anna wins 3-0.
        XCTAssertTrue(app.staticTexts["Anna vs Erik"].waitForExistence(timeout: 5))
        app.buttons["startMatch"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for key in checkout { app.buttons[key].tap() }              // Leg 1: Anna starts.
        for _ in 0..<3 { app.buttons["Miss"].tap() }                 // Leg 2: Erik starts and misses.
        for key in checkout { app.buttons[key].tap() }
        for key in checkout { app.buttons[key].tap() }              // Leg 3: Anna starts.
        app.buttons["Done"].tap()

        XCTAssertTrue(app.staticTexts["Champion"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Anna"].exists)
        screenshot(app, "tn-2-champion")

        // History lists the completed tournament.
        app.tabBars.buttons["History"].tap()
        app.buttons["Tournaments"].tap()
        XCTAssertTrue(app.staticTexts["Champion: Anna"].waitForExistence(timeout: 3))
    }

    /// The core flow (UX §11): start, darts with doubles and triples, undo, save and exit, resume, finish.
    @MainActor
    func testCoreFlow() throws {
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
        app.tabBars.buttons["Play"].tap()
        app.staticTexts["X01"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.waitForExistence(timeout: 3))
        score101.tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"]) }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))

        func panel(_ prefix: String) -> XCUIElement {
            app.otherElements.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        }
        // Anna: T20 D10 1 = 81, 20 left.
        for key in ["Triple", "Triple 20", "Double", "Double 10", "1"] { app.buttons[key].tap() }
        XCTAssertTrue(panel("Erik, 101 remaining").waitForExistence(timeout: 3), "Erik throws next")
        // Erik: 5, then undo it.
        app.buttons["5"].tap()
        XCTAssertTrue(panel("Erik, 96 remaining").waitForExistence(timeout: 3))
        app.buttons["Undo"].tap()
        XCTAssertTrue(panel("Erik, 101 remaining").waitForExistence(timeout: 3))
        XCTAssertFalse(panel("Erik, 101 remaining, this visit").exists, "The undo removed the dart")

        // Save and exit, then resume from the Play tab.
        app.buttons["Leave game"].tap()
        app.buttons["Save & Exit"].tap()
        let resume = app.buttons.matching(NSPredicate(format: "label CONTAINS '101'")).firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(panel("Erik, 101 remaining").waitForExistence(timeout: 5), "The resumed game has the same state")

        // Erik: three misses. Anna: D10 finishes.
        for key in ["Miss", "Miss", "Miss", "Double", "Double 10"] { app.buttons[key].tap() }
        XCTAssertTrue(app.staticTexts["Anna wins"].waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["New Game"].waitForExistence(timeout: 5))
    }

    /// A second player with the same name (other case, extra spaces) cannot be saved.
    @MainActor
    func testDuplicatePlayerName() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
        app.launch()
        app.tabBars.buttons["Players"].tap()
        for name in ["Anna", " anna "] {
            app.buttons["Add Player"].firstMatch.tap()
            let field = app.textFields["Name"]
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            field.typeText(name)
            if name == "Anna" { app.buttons["Save"].tap() }
        }
        XCTAssertTrue(app.staticTexts["A player with the name anna already exists."].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Save"].isEnabled)
    }

    /// The checkout style in the player editor: "My Choice" shows the number and the double.
    @MainActor
    func testCheckoutStyleSetting() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
        app.launch()
        app.tabBars.buttons["Players"].tap()
        app.buttons["Add Player"].firstMatch.tap()
        let field = app.textFields["Name"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText("Sara\n") // Return closes the keyboard, so that the picker is reachable.
        // A picker button has the value in its label, for example "Checkout Routes, Learned".
        tapWhenReachable(app, app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Checkout Routes'")).firstMatch)
        // A swipe closes an open menu, so the menu items get a plain tap.
        XCTAssertTrue(app.buttons["My Choice"].waitForExistence(timeout: 3))
        app.buttons["My Choice"].tap()
        let favourite = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Favourite Double'")).firstMatch
        tapWhenReachable(app, favourite)
        XCTAssertTrue(app.buttons["D9"].waitForExistence(timeout: 3))
        app.buttons["D9"].tap()
        screenshot(app, "checkout-style")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'D9'")).firstMatch.waitForExistence(timeout: 3),
                      "The favourite double shows D9")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Sara"].waitForExistence(timeout: 3))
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
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for key in ["Triple", "Triple 20", "20", "5"] { app.buttons[key].tap() }
        screenshot(app, "\(prefix)-3-game")
        app.buttons["Leave game"].tap()
        app.buttons["Discard Game"].tap()
        let discard = app.alerts.buttons["Discard Game"]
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

    /// The player profile: key numbers, consistency, records, the board with a tapped segment, and the
    /// usual scoring target in the editor. Saves screenshots when SCREENSHOT_DIR is set.
    @MainActor
    func testPlayerProfileAndBoard() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        if ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "pf"

        app.tabBars.buttons["Players"].tap()
        app.staticTexts["Anna"].firstMatch.tap()
        // The value of the "X01 Darts" card shows only after the load (the placeholder value is "000"). At large text
        // the rows below the screen do not exist yet, so the test does not wait for them here.
        let games = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'X01 Darts, ' AND NOT label CONTAINS '000'")).firstMatch
        XCTAssertTrue(games.waitForExistence(timeout: 20), "The profile loads")
        let high = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'All-Time High'")).firstMatch
        if !high.exists { app.swipeUp() }
        XCTAssertTrue(high.waitForExistence(timeout: 3), "The all-time high shows")
        screenshot(app, "\(prefix)-1-profile")
        app.swipeUp()
        screenshot(app, "\(prefix)-2-profile-more")
        app.swipeDown()
        sleep(1)
        // A slow drag without momentum: the rows of "Your Game" move to the middle of the screen.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))

        tapWhenReachable(app, app.buttons["profileConsistency"])
        XCTAssertTrue(app.staticTexts["What It Means"].firstMatch.waitForExistence(timeout: 5), "The consistency sheet opens")
        screenshot(app, "\(prefix)-3-consistency")
        app.buttons["Done"].tap()

        tapWhenReachable(app, app.buttons["profileRecords"])
        XCTAssertTrue(app.navigationBars["Records"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Highest Visit"].exists, "The first values show as records")
        screenshot(app, "\(prefix)-4-records")
        app.navigationBars.buttons.firstMatch.tap()

        tapWhenReachable(app, app.buttons["profileBoard"])
        let dartboard = app.descendants(matching: .any)["dartboard"]
        XCTAssertTrue(dartboard.waitForExistence(timeout: 3))
        // Points that do not depend on the exact board size: the centre, and 60 pt up and right of it
        // (inside the inner single area for each board size on an iPhone).
        let centre = dartboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let detail = app.staticTexts["heatmapDetail"]
        for (offset, expected) in [(CGVector(dx: 0, dy: 0), "Bull: "), (CGVector(dx: 60, dy: 0), "6: "),
                                   (CGVector(dx: 0, dy: -60), "20: ")] {
            centre.withOffset(offset).tap()
            XCTAssertTrue(detail.label.hasPrefix(expected), "Expected \(expected) but got: \(detail.label)")
        }
        screenshot(app, "\(prefix)-5-board-hits")
        for mode in ["Doubles", "Triples", "Accuracy"] {
            // At accessibility sizes the mode picker is a menu: open it first.
            if !app.buttons[mode].exists {
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show'")).firstMatch.tap()
            }
            app.buttons[mode].firstMatch.tap()
            screenshot(app, "\(prefix)-6-board-\(mode.lowercased())")
        }
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["Edit"].tap()
        tapWhenReachable(app, app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Usual Scoring Target'")).firstMatch,
                         timeout: 3)
        screenshot(app, "\(prefix)-7-editor-target")
    }

    /// Phase 5: the Strategy screen, the achievements, the setup presets, Undo Last Visit and the CSV export button.
    /// Saves screenshots when SCREENSHOT_DIR is set.
    @MainActor
    func testPhase5Screens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        let large = ProcessInfo.processInfo.environment["LARGE_TEXT"] != nil
        if large {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        let prefix = ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "p5"

        app.tabBars.buttons["Players"].tap()
        app.staticTexts["Anna"].firstMatch.tap()
        let games = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'X01 Darts, ' AND NOT label CONTAINS '000'")).firstMatch
        XCTAssertTrue(games.waitForExistence(timeout: 20), "The profile loads")
        tapWhenReachable(app, app.buttons["profileStrategy"])
        XCTAssertTrue(app.navigationBars["Strategy"].waitForExistence(timeout: 3))
        let scoring = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Scoring Targets'")).firstMatch
        XCTAssertTrue(scoring.waitForExistence(timeout: 20), "The strategy loads")
        screenshot(app, "\(prefix)-1-strategy")
        app.swipeUp()
        screenshot(app, "\(prefix)-2-strategy-checkouts")
        app.navigationBars.buttons.firstMatch.tap()

        tapWhenReachable(app, app.buttons["profileRecords"])
        XCTAssertTrue(app.navigationBars["Records"].waitForExistence(timeout: 3))
        // The records come first in groups: find the achievements header before the list scrolls past it.
        let achievements = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Achievements'")).firstMatch
        tapWhenReachable(app, achievements)
        XCTAssertTrue(achievements.exists || large, "The achievements header shows")
        tapWhenReachable(app, app.staticTexts["Nine-Darter"])
        screenshot(app, "\(prefix)-3-achievements")
        app.navigationBars.buttons.firstMatch.tap()

        // Presets: save the setup, apply it, then delete it (UserDefaults stays between the tests).
        app.tabBars.buttons["Play"].tap()
        app.staticTexts["X01"].firstMatch.tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"]) }
        app.buttons["Presets"].firstMatch.tap()
        app.buttons["Save as Preset…"].tap()
        let field = app.textFields["Name"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        // Tap the end of the field, so that the delete keys clear the suggested name.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 60) + "Office 501\n")
        // Return saves. Wait until the sheet has closed: a tap during the animation does not open the menu.
        let sheetGone = expectation(for: NSPredicate(format: "exists == false"),
                                    evaluatedWith: app.navigationBars["Save as Preset"])
        wait(for: [sheetGone], timeout: 5)
        app.buttons["Presets"].firstMatch.tap()
        let office = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Office 501'")).firstMatch
        XCTAssertTrue(office.waitForExistence(timeout: 3), "The preset is in the menu")
        screenshot(app, "\(prefix)-4-presets")
        office.tap()
        tapWhenReachable(app, app.buttons["Start"])

        // Undo Last Visit: 2 darts of Anna go away together.
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for key in ["Triple", "Triple 20", "5"] { app.buttons[key].tap() }
        app.buttons["More"].tap()
        app.buttons["Undo Last Visit"].tap()
        // The message is hidden from VoiceOver (an announcement tells it): check that both darts went away.
        XCTAssertFalse(app.buttons["Undo"].isEnabled, "No darts are left")
        screenshot(app, "\(prefix)-5-undo-visit")
        app.buttons["Leave game"].tap()
        app.buttons["Discard Game"].tap()
        let discard = app.alerts.buttons["Discard Game"]
        XCTAssertTrue(discard.waitForExistence(timeout: 3))
        discard.tap()
        XCTAssertTrue(app.staticTexts["New Game"].waitForExistence(timeout: 5), "Back on the Play tab")

        app.staticTexts["X01"].firstMatch.tap()
        app.buttons["Presets"].firstMatch.tap()
        app.buttons["Delete Preset"].tap()
        app.buttons["Office 501"].tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete Preset'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "The delete asks first")
        confirm.tap()

        app.tabBars.buttons["Settings"].tap()
        tapWhenReachable(app, app.buttons["Export CSV Tables"])
        screenshot(app, "\(prefix)-6-settings-csv")
    }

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
            XCTAssertTrue(confirm.waitForExistence(timeout: 3))
            confirm.tap()
            // The list can be scrolled, so the "New Game" header can be off screen.
            XCTAssertTrue(app.navigationBars["Play"].waitForExistence(timeout: 5), "Back on the Play tab")
            // `tapWhenReachable` scrolls only down the list: start the next search at the top.
            for _ in 0..<4 { app.swipeDown() }
        }

        // The profile: the records in groups, the misses under the board.
        app.tabBars.buttons["Players"].tap()
        app.staticTexts["Anna"].firstMatch.tap()
        let games = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'X01 Darts, ' AND NOT label CONTAINS '000'")).firstMatch
        XCTAssertTrue(games.waitForExistence(timeout: 20), "The profile loads")
        shot("1-profile")
        tapWhenReachable(app, app.buttons["profileRecords"])
        XCTAssertTrue(app.navigationBars["Records"].waitForExistence(timeout: 3))
        let averages = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Averages'")).firstMatch
        XCTAssertTrue(averages.waitForExistence(timeout: 3), "The records show in groups")
        shot("2-records")
        app.navigationBars.buttons.firstMatch.tap()
        tapWhenReachable(app, app.buttons["profileBoard"])
        XCTAssertTrue(app.descendants(matching: .any)["dartboard"].waitForExistence(timeout: 3))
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
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        // The first player is Anna or Erik (the setup can remember a random order). The first visit: 1, Miss, 2.
        for key in ["1", "Miss", "2", "5"] { app.buttons[key].tap() }
        let lastVisit = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'last visit 1, hit, Miss, 2, hit'")).firstMatch
        XCTAssertTrue(lastVisit.waitForExistence(timeout: 3), "The row shows the hits of the last visit")
        shot("4-klockan")
        discard()

        // Treben: the large number has the label "This Visit".
        tapWhenReachable(app, app.staticTexts["Treben"].firstMatch)
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        tapWhenReachable(app, app.buttons["Start"])
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for key in ["Triple", "Triple 20", "Miss", "Miss", "20"] { app.buttons[key].tap() }
        shot("5-treben")
        discard()

        // X01: the summary above Start says "Handicap", and the checkout route has a flag.
        tapWhenReachable(app, app.staticTexts["X01"].firstMatch)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.waitForExistence(timeout: 3))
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
            XCTAssertTrue(erik.waitForExistence(timeout: 5))
            erik.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()  // The "+" of the stepper.
            let summary = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '· Handicap'")).firstMatch
            let found = summary.waitForExistence(timeout: 5)
            shot("6-x01-handicap")
            XCTAssertTrue(found, "The summary above Start says Handicap")
            // Turn the handicap off again: the setup remembers it for the other tests.
            tapWhenReachable(app, handicap)
            if handicap.value as? String == "1" {
                handicap.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            }
            XCTAssertFalse(summary.waitForExistence(timeout: 1), "No handicap after the switch is off")
        }
        tapWhenReachable(app, app.buttons["Start"])
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        app.buttons["Triple"].tap()
        app.buttons["Triple 20"].tap()
        let route = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', checkout '")).firstMatch
        XCTAssertTrue(route.waitForExistence(timeout: 3), "41 left: the panel shows a checkout")
        shot("7-x01-checkout")
        discard()

        // Tournament with 3 players: no Quarter-Finals.
        tapWhenReachable(app, app.staticTexts["New Tournament"].firstMatch)
        XCTAssertTrue(app.textFields["tournamentName"].waitForExistence(timeout: 3))
        for name in ["Anna", "Erik", "Sara"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        tapWhenReachable(app, app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Final'")).firstMatch)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Quarter-Finals'")).firstMatch.exists,
                       "3 players play no Quarter-Finals")
        shot("8-tournament-setup")
    }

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
            XCTAssertTrue(confirm.waitForExistence(timeout: 3))
            confirm.tap()
            XCTAssertTrue(app.navigationBars["Play"].waitForExistence(timeout: 5), "Back on the Play tab")
            for _ in 0..<4 { app.swipeDown() }
        }

        // Klockan: the rows keep their size when the turn changes, and the dart count stays.
        start("Klockan")
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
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
        XCTAssertTrue(count.waitForExistence(timeout: 3), "The row of the first player shows target Bull and 21 darts")
        shot("3-klockan-bull")
        discard()

        // Colours: the colour of the round above the pad.
        start("Colours")
        let banner = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Colour '")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 3), "The colour banner shows")
        for key in ["Double", "Double 20", "19", "Triple", "Triple 19", "Miss", "Miss", "Outer bull"] { app.buttons[key].tap() }
        shot("4-colours")
        discard()

        // Random: Start shows the drawn game, Play starts it.
        tapWhenReachable(app, app.staticTexts["Random"].firstMatch)
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        shot("5-random-setup")
        tapWhenReachable(app, app.buttons["Start"])
        let play = app.buttons["randomPlay"]
        XCTAssertTrue(play.waitForExistence(timeout: 3), "The drawn game shows")
        shot("6-random-reveal")
        play.tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 5), "The drawn game starts")
        shot("7-random-game")
        discard()

        // Stats: 60+, 100+, 140+ and 180 of each player.
        app.tabBars.buttons["Stats"].tap()
        selectStatsGameType(app, "X01 (all)")
        let scoring = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Scoring'")).firstMatch
        XCTAssertTrue(scoring.waitForExistence(timeout: 20), "The Scoring card shows")
        tapWhenReachable(app, scoring)
        shot("8-stats-scoring")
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
            XCTAssertTrue(resume.waitForExistence(timeout: 10), "The seeded game is in Resume")
            resume.tap()
            XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 5))
            // The all-time averages load in the background. Anna is far above her average, Erik far below.
            let above = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH 'Anna' AND label CONTAINS 'above your all-time average'"))
                .firstMatch
            let below = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH 'Erik' AND label CONTAINS 'below your all-time average'"))
                .firstMatch
            XCTAssertTrue(above.waitForExistence(timeout: 20), "Anna's average is above the all-time average")
            XCTAssertTrue(below.waitForExistence(timeout: 5), "Erik's average is below the all-time average")
            screenshot(app, "\(prefix)-\(count)p")
            app.terminate()
        }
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
        XCTAssertTrue(games.waitForExistence(timeout: 20), "The profile loads")
        // The insights follow the key numbers: a slow drag moves them to the middle of the screen.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        sleep(1)
        screenshot(app, "\(prefix)-1-profile-insights")
        let advice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'advice.'")).firstMatch
        tapWhenReachable(app, advice)
        if app.navigationBars["Details"].waitForExistence(timeout: 3) {
            screenshot(app, "\(prefix)-2-advice-detail")
            // At large text the numbers are below the fold of the sheet.
            let confidence = app.staticTexts["Confidence"].firstMatch
            if !confidence.exists { app.swipeUp() }
            XCTAssertTrue(confidence.waitForExistence(timeout: 3), "The detail shows the confidence")
            app.buttons["Done"].tap()
        } else {
            XCTFail("The sample data gives no insight and no advice for Anna")
        }

        tapWhenReachable(app, app.buttons["statsAdvanced"])
        XCTAssertTrue(app.navigationBars["Advanced X01"].waitForExistence(timeout: 5), "The advanced statistics open")
        screenshot(app, "\(prefix)-3-advanced")
        app.navigationBars.buttons.firstMatch.tap()

        app.tabBars.buttons["History"].tap()
        let summary = app.buttons["sessionSummary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        summary.tap()
        XCTAssertTrue(app.staticTexts["Games"].firstMatch.waitForExistence(timeout: 20), "The session summary loads")
        screenshot(app, "\(prefix)-4-session-summary")
        app.swipeUp()
        screenshot(app, "\(prefix)-5-session-summary-more")
    }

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
            XCTAssertTrue(app.navigationBars["Play"].waitForExistence(timeout: 5))
            // The list can stay scrolled down (for example after Training History): scroll up to the row.
            for _ in 0..<8 where !app.staticTexts[title].firstMatch.waitForExistence(timeout: 0.5) { app.swipeDown() }
            for _ in 0..<2 where !app.navigationBars[title].exists {
                tapWhenReachable(app, app.staticTexts[title].firstMatch)
                _ = app.navigationBars[title].waitForExistence(timeout: 3)
            }
            if !app.navigationBars[title].waitForExistence(timeout: 5) { shot("fail-\(title)") }
            XCTAssertTrue(app.navigationBars[title].exists, "\(title) opens")
        }
        func discard() {
            app.buttons["Leave game"].tap()
            app.buttons["Discard Game"].firstMatch.tap()
            let confirm = app.alerts.buttons["Discard Game"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 3))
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
            XCTAssertTrue(app.staticTexts[result].waitForExistence(timeout: 5), "\(result) shows")
        }

        app.tabBars.buttons["Play"].tap()
        tapWhenReachable(app, app.staticTexts["Training History"].firstMatch, timeout: 5)
        XCTAssertTrue(app.navigationBars["Training History"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Personal Bests"].waitForExistence(timeout: 20), "The history loads")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Play"].waitForExistence(timeout: 3))
        sleep(1)
        shot("1-play-train")

        // B1 Daily challenge: all darts, then the result with "Again".
        open("Daily Challenge")
        XCTAssertTrue(app.staticTexts["Your best today"].waitForExistence(timeout: 3))
        sleep(1)
        shot("2-daily-setup")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for key in ["Double", "Double 1", "Miss", "2"] { app.buttons[key].tap() }
        shot("3-daily-play")
        throwUntil("Miss", result: "Training Complete", limit: 30)
        XCTAssertTrue(app.buttons["Again"].exists)
        sleep(1)
        shot("4-daily-result")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Play"].waitForExistence(timeout: 5))

        // B2 Target practice: one target.
        open("Target Practice")
        sleep(2)
        shot("5-practice-setup")
        app.buttons["One Target"].tap()
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for key in ["Double", "Double 20", "20", "Miss"] { app.buttons[key].tap() }
        shot("6-practice-play")
        discard()

        // B3 Checkout trainer.
        open("Checkout Trainer")
        sleep(1)
        shot("7-checkout-setup")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for _ in 0..<9 { app.buttons["Miss"].tap() }
        app.buttons["Miss"].tap()
        shot("8-checkout-play")
        throwUntil("Miss", result: "Training Complete", limit: 90)
        shot("9-checkout-result")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Play"].waitForExistence(timeout: 5))

        // B4 Beat your average: 10 visits of 60.
        open("Beat Your Average")
        let target = app.textFields["targetAverage"]
        XCTAssertTrue(target.waitForExistence(timeout: 3))
        sleep(2)
        shot("10-beat-setup")
        if (target.value as? String ?? "").isEmpty {
            target.tap()
            target.typeText("50")
        }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for _ in 0..<6 { app.buttons["20"].tap() }
        shot("11-beat-play")
        for _ in 0..<24 { app.buttons["20"].tap() }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Target'")).firstMatch
            .waitForExistence(timeout: 5))
        shot("12-beat-result")
        app.buttons["Done"].tap()

        // B5 Three-dart challenge.
        open("Three-Dart Challenge")
        sleep(1)
        shot("13-three-dart-setup")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 3))
        for key in ["20", "Triple", "Triple 19", "Miss"] { app.buttons[key].tap() }
        shot("14-three-dart-play")
        discard()

        // The history with the daily challenge and the bests.
        open("Training History")
        // At large text, the daily challenges can be below the screen: wait for the first section.
        XCTAssertTrue(app.staticTexts["Personal Bests"].waitForExistence(timeout: 20))
        sleep(1)
        shot("15-history")

        // The History tab marks training games.
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Training"].firstMatch.waitForExistence(timeout: 5))
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Daily Challenge'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Visits"].waitForExistence(timeout: 5))
        shot("16-history-detail")
    }

    /// The legacy parts of the Stats tab and Settings, with sample data.
    @MainActor
    func testLegacyStatsScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        app.launch()
        app.tabBars.buttons["Stats"].tap()
        selectStatsGameType(app, "X01 (all)")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Old App Stats'")).firstMatch.waitForExistence(timeout: 5))
        sleep(2)
        screenshot(app, "lg-1-stats")
        app.swipeUp()
        screenshot(app, "lg-2-stats-more")
        app.swipeUp()
        app.swipeUp()
        let leaderboard = app.buttons["Leaderboard"]
        XCTAssertTrue(leaderboard.waitForExistence(timeout: 3))
        leaderboard.tap()
        XCTAssertTrue(app.staticTexts["Games"].firstMatch.waitForExistence(timeout: 3))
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
            if button.waitForExistence(timeout: 2) { button.tap() }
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
        guard app.buttons["Miss"].waitForExistence(timeout: 5) else { return }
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
        _ = app.staticTexts["Resume"].waitForExistence(timeout: 5)
        shot("10-play-resume")

        // Resume and finish: result screen.
        tapWhenReachable(app, app.buttons.matching(NSPredicate(format: "label CONTAINS '101'")).firstMatch)
        if app.buttons["Miss"].waitForExistence(timeout: 5) {
            app.buttons["1"].tap()
            app.buttons["Double"].tap()
            app.buttons["Double 20"].tap()
            // With 3 players, the result offers play on: "End Game" closes it.
            _ = app.buttons["End Game"].waitForExistence(timeout: 3)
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
            _ = app.staticTexts["New Game"].waitForExistence(timeout: 5)
            tapWhenReachable(app, app.staticTexts[play.mode].firstMatch)
            for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 1) }
            shot("\(12 + index * 2)-setup-\(play.mode.lowercased())")
            tapWhenReachable(app, app.buttons["Start"])
            guard app.buttons["Miss"].waitForExistence(timeout: 5) else { continue }
            for key in play.darts { app.buttons[key].tap() }
            shot("\(13 + index * 2)-game-\(play.mode.lowercased())")
            app.buttons["Leave game"].tap()
            tapWhenReachable(app, app.buttons["Discard Game"])
            if index == 0 { shot("18-discard-alert") }
            tapWhenReachable(app, app.alerts.buttons["Discard Game"])
        }

        // History.
        _ = app.staticTexts["New Game"].waitForExistence(timeout: 5)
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

    /// Opens the filter sheet of the Stats tab, selects a game type and closes the sheet.
    @MainActor
    private func selectStatsGameType(_ app: XCUIApplication, _ title: String) {
        let filters = app.buttons["Filters"]
        XCTAssertTrue(filters.waitForExistence(timeout: 5))
        filters.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Game'")).firstMatch.tap()
        let option = app.buttons[title].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 3))
        option.tap()
        app.buttons["Done"].tap()
    }

    /// Taps the element when it exists. Before the tap, it swipes (at most 15 times) until the element is
    /// hittable and in the upper 70 % of the screen, so that a bottom bar (for example Start) does not cover it.
    /// Does nothing if the element is not found after the swipes.
    @MainActor
    private func tapWhenReachable(_ app: XCUIApplication, _ element: XCUIElement, timeout: TimeInterval = 3) {
        var tries = 0
        // A lazy list makes a row only when it scrolls into view.
        while !element.waitForExistence(timeout: tries == 0 ? timeout : 0.5), tries < 25 {
            app.swipeUp()
            tries += 1
        }
        guard element.exists else { return }
        let limit = app.frame.height * 0.7
        let top = app.frame.height * 0.15
        // Short, slow drags without momentum: a swipe moves the list by most of a screen and can jump past the row.
        func drag(up: Bool) {
            let (from, to) = up ? (0.6, 0.35) : (0.35, 0.6)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
        }
        while element.exists, tries < 40 {
            let midY = element.frame.midY
            if element.isHittable, midY >= top, midY <= limit { break }
            drag(up: midY > limit)
            tries += 1
            usleep(300_000)
            // The element does not move (a bottom bar, or the end of a list): stop.
            if element.frame.midY == midY { break }
        }
        // Never tap under the status bar: a tap there scrolls the list to the top.
        if element.exists, element.isHittable, element.frame.midY >= top { element.tap() }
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
