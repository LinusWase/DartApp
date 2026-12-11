import XCTest

/// The main flows: players, X01 games, undo, resume, rematch and the player editor.
/// The UI tests use an in-memory store, so they do not touch real data.
final class DartsUITests: DartsUITestCase {
    @MainActor
    func testPlayX01Flow() throws {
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
        XCTAssertTrue(app.staticTexts["Erik"].appears(within: 3))
        screenshot(app, "1-players")

        app.tabBars.buttons["Play"].tap()
        app.staticTexts["X01"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.appears(within: 3))
        score101.tap()
        for name in ["Anna", "Erik"] {
            app.buttons["Add \(name)"].tap()
        }
        screenshot(app, "2-setup")
        app.buttons["Start"].tap()

        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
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
        XCTAssertTrue(app.staticTexts["Resume"].appears(within: 3))
        screenshot(app, "5-resume")

        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["In progress"].appears(within: 3))
        screenshot(app, "6-history")
        app.staticTexts["In progress"].tap()
        XCTAssertTrue(app.buttons["Resume Game"].appears(within: 3))
        screenshot(app, "7-history-detail")

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Export Backup"].appears(within: 3))
        screenshot(app, "8-settings")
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
            XCTAssertTrue(field.appears(within: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }
        app.tabBars.buttons["Play"].tap()
        app.staticTexts["X01"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.appears(within: 3))
        score101.tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"]) }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))

        func panel(_ prefix: String) -> XCUIElement {
            app.otherElements.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        }
        // Anna: T20 D10 1 = 81, 20 left.
        for key in ["Triple", "Triple 20", "Double", "Double 10", "1"] { app.buttons[key].tap() }
        XCTAssertTrue(panel("Erik, 101 remaining").appears(within: 3), "Erik throws next")
        // Erik: 5, then undo it.
        app.buttons["5"].tap()
        XCTAssertTrue(panel("Erik, 96 remaining").appears(within: 3))
        app.buttons["Undo"].tap()
        XCTAssertTrue(panel("Erik, 101 remaining").appears(within: 3))
        XCTAssertFalse(panel("Erik, 101 remaining, this visit").exists, "The undo removed the dart")

        // Save and exit, then resume from the Play tab.
        app.buttons["Leave game"].tap()
        app.buttons["Save & Exit"].tap()
        let resume = app.buttons.matching(NSPredicate(format: "label CONTAINS '101'")).firstMatch
        XCTAssertTrue(resume.appears(within: 5))
        resume.tap()
        XCTAssertTrue(panel("Erik, 101 remaining").appears(within: 5), "The resumed game has the same state")

        // Erik: three misses. Anna: D10 finishes.
        for key in ["Miss", "Miss", "Miss", "Double", "Double 10"] { app.buttons[key].tap() }
        XCTAssertTrue(app.staticTexts["Anna wins"].appears(within: 3))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["New Game"].appears(within: 5))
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
            XCTAssertTrue(field.appears(within: 3))
            field.tap()
            field.typeText(name)
            app.buttons["Save"].tap()
        }
        app.tabBars.buttons["Play"].tap()
        app.staticTexts["X01"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Score'")).firstMatch.tap()
        let score101 = app.buttons["101"].firstMatch
        XCTAssertTrue(score101.appears(within: 3))
        score101.tap()
        for name in ["Anna", "Erik"] { tapWhenReachable(app, app.buttons["Add \(name)"]) }
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        // Anna: T20 1 D20 = 101.
        for key in ["Triple", "Triple 20", "1", "Double", "Double 20"] { app.buttons[key].tap() }

        let rematch = app.buttons["Rematch"]
        XCTAssertTrue(rematch.appears(within: 3))
        rematch.tap()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3), "The rematch starts at once")
        XCTAssertTrue(app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Erik, 101 remaining'"))
            .firstMatch.appears(within: 3), "Erik starts the rematch")
        app.buttons["Leave game"].tap()
        app.buttons["Save & Exit"].tap()

        // The Play tab offers a rematch of the last completed game.
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rematch'")).firstMatch
        XCTAssertTrue(card.appears(within: 5))
        screenshot(app, "rm-1-play")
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
            XCTAssertTrue(field.appears(within: 3))
            field.tap()
            field.typeText(name)
            if name == "Anna" { app.buttons["Save"].tap() }
        }
        XCTAssertTrue(app.staticTexts["A player with the name anna already exists."].appears(within: 3))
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
        XCTAssertTrue(field.appears(within: 3))
        field.tap()
        field.typeText("Sara\n") // Return closes the keyboard, so that the picker is reachable.
        // A picker button has the value in its label, for example "Checkout Routes, Learned".
        tapWhenReachable(app, app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Checkout Routes'")).firstMatch)
        // A swipe closes an open menu, so the menu items get a plain tap.
        XCTAssertTrue(app.buttons["My Choice"].appears(within: 3))
        app.buttons["My Choice"].tap()
        let favourite = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Favourite Double'")).firstMatch
        tapWhenReachable(app, favourite)
        XCTAssertTrue(app.buttons["D9"].appears(within: 3))
        app.buttons["D9"].tap()
        screenshot(app, "checkout-style")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'D9'")).firstMatch.appears(within: 3),
                      "The favourite double shows D9")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Sara"].appears(within: 3))
    }
}
