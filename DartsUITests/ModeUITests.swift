import XCTest

/// The other game modes, the rules sheet, play on for places and the delete of a game.
final class ModeUITests: DartsUITestCase {
    @MainActor
    func testOtherModes() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore"]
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
            if play.mode == "Treben", app.buttons["Lives"].appears(within: 2) { app.buttons["Lives"].tap() }
            for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
            tapWhenReachable(app, app.buttons["Start"])
            XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
            for key in play.darts { app.buttons[key].tap() }
            if play.mode == "Treben" {
                let lostLife = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label CONTAINS 'Last 3 · Lost a life'")).firstMatch
                XCTAssertTrue(lostLife.appears(within: 3))
            }
            screenshot(app, "mode-\(play.mode)")
            app.buttons["Leave game"].tap()
            app.buttons["Save & Exit"].tap()
            // The list can be scrolled down, so the "Resume" header can be off screen. Check the Play screen.
            XCTAssertTrue(app.navigationBars["Play"].appears(within: 3))
        }
        app.swipeDown()
        XCTAssertTrue(app.staticTexts["Resume"].appears(within: 3))
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Cricket · 20 rounds"].appears(within: 3))
        app.staticTexts["Cricket · 20 rounds"].tap()
        XCTAssertTrue(app.buttons["Resume Game"].appears(within: 3))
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
            XCTAssertTrue(field.appears(within: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }

        // Rules sheet on the Klockan setup.
        app.tabBars.buttons["Play"].tap()
        app.staticTexts["Klockan"].firstMatch.tap()
        app.buttons["Rules"].tap()
        XCTAssertTrue(app.staticTexts["Equal turns"].appears(within: 3))
        screenshot(app, "po-1-rules")
        app.buttons["Done"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // X01 101 with 3 players: Anna wins, the others play on.
        app.staticTexts["X01"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.appears(within: 3))
        score101.tap()
        for name in ["Anna", "Erik", "Sara"] {
            let add = app.buttons["Add \(name)"]
            XCTAssertTrue(add.appears(within: 2))
            if !add.isHittable { app.swipeUp() }
            add.tap()
        }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        app.buttons["Triple"].tap(); app.buttons["Triple 20"].tap()
        app.buttons["1"].tap()
        app.buttons["Double"].tap(); app.buttons["Double 20"].tap()
        let continueButton = app.buttons["Continue for 2nd Place"]
        XCTAssertTrue(continueButton.appears(within: 3))
        screenshot(app, "po-2-result")
        continueButton.tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        app.buttons["20"].tap()
        screenshot(app, "po-3-play-on")
        app.buttons["Leave game"].tap()
        let endGame = app.buttons["End Game"]
        XCTAssertTrue(endGame.appears(within: 3), "Leaving during play on asks first")
        endGame.tap()
        XCTAssertTrue(app.staticTexts["New Game"].appears(within: 5), "Back on the Play tab")

        // Delete the game from its History detail.
        app.tabBars.buttons["History"].tap()
        let row = app.staticTexts["101 · Double Out · First to 1 leg"].firstMatch
        XCTAssertTrue(row.appears(within: 5))
        row.tap()
        app.buttons["Delete"].tap()
        let confirm = app.buttons["Delete Game"]
        XCTAssertTrue(confirm.appears(within: 3))
        screenshot(app, "po-4-delete-confirm")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["No Games"].appears(within: 3))
    }
}
