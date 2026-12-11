import XCTest

/// The modes Showdown, Checkout Clash, Dart Cartographer, The Heist and Double or Nothing.
final class PartyModeUITests: DartsUITestCase {
    private var app: XCUIApplication!

    /// Starts the app with the sample data in an in-memory store.
    @MainActor
    private func launch() {
        app = XCUIApplication()
        app.launchArguments = ["-uiTestingInMemoryStore", "-uiTestingSampleData"]
        app.launch()
    }

    @MainActor
    private func shot(_ name: String) {
        screenshot(app, "\(ProcessInfo.processInfo.environment["SCREENSHOT_PREFIX"] ?? "pm")-\(name)")
    }

    /// Opens the setup of a mode, adds Anna and Erik and starts the game.
    @MainActor
    private func start(_ mode: String, players: [String] = ["Anna", "Erik"]) {
        tapWhenReachable(app, app.staticTexts[mode].firstMatch)
        for name in players { tapWhenReachable(app, app.buttons["Add \(name)"], timeout: 2) }
        tapWhenReachable(app, app.buttons["Start"])
        XCTAssertTrue(app.buttons["Miss"].appears(within: 5), "The \(mode) game starts")
    }

    @MainActor
    private func element(labelBeginsWith text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    @MainActor
    private func discard() {
        app.buttons["Leave game"].tap()
        app.buttons["Discard Game"].tap()
        let confirm = app.alerts.buttons["Discard Game"]
        XCTAssertTrue(confirm.appears(within: 3))
        confirm.tap()
        XCTAssertTrue(app.navigationBars["Play"].appears(within: 5), "Back on the Play tab")
    }

    /// Showdown: the twist of the round shows above the pad, and the rows are the Klockan rows.
    @MainActor
    func testShowdown() throws {
        launch()
        start("Showdown")
        XCTAssertTrue(element(labelBeginsWith: "Twist ").appears(within: 3), "The twist banner shows")
        for key in ["Double", "Double 1", "Triple", "Triple 2", "3", "Miss", "Miss", "Miss"] { app.buttons[key].tap() }
        XCTAssertTrue(app.staticTexts["Round 2"].appears(within: 3), "The second round starts after 2 visits")
        shot("1-showdown")
        discard()
    }

    /// Checkout Clash: the panel shows the score left and a route, and the grid shows the result of the round.
    @MainActor
    func testCheckoutClash() throws {
        launch()
        start("Checkout Clash")
        XCTAssertTrue(element(labelBeginsWith: "Anna throws at ").appears(within: 3), "The panel of Anna shows")
        for key in ["Miss", "Miss", "Miss", "Triple", "Triple 1", "Miss", "Miss"] { app.buttons[key].tap() }
        // After round 1, Erik leads: his score left is lower. The message tells it until the next dart.
        XCTAssertTrue(element(labelBeginsWith: "Round 1 to Erik").appears(within: 3), "The round result shows")
        shot("2-checkout-clash")
        discard()
    }

    /// Dart Cartographer: a double claims a wedge, the board and the rows show it.
    @MainActor
    func testCartographer() throws {
        launch()
        start("Dart Cartographer")
        for key in ["Double", "Double 20", "Double", "Double 1"] { app.buttons[key].tap() }
        XCTAssertTrue(element(labelBeginsWith: "Anna claims 1").appears(within: 3), "The claim message shows")
        XCTAssertTrue(element(labelBeginsWith: "Board. Anna: 20, 1").appears(within: 3), "The board shows the wedges")
        app.buttons["Miss"].tap()
        for key in ["5", "5", "Miss"] { app.buttons[key].tap() }
        shot("3-cartographer")
        discard()
    }

    /// The Heist: the lock above the pad and the alarm. 25 misses set off the alarm, and the team loses.
    @MainActor
    func testHeist() throws {
        launch()
        start("The Heist")
        XCTAssertTrue(element(labelBeginsWith: "Lock 1, target ").appears(within: 3), "The lock banner shows")
        for _ in 0..<4 { app.buttons["Miss"].tap() }
        XCTAssertTrue(element(labelBeginsWith: "Alarm 4 of 25").appears(within: 3), "The alarm counts the misses")
        shot("4-heist")
        for _ in 0..<21 { app.buttons["Miss"].tap() }
        XCTAssertTrue(app.staticTexts["The Alarm Went Off"].appears(within: 5), "The team result shows")
        shot("5-heist-result")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Play"].appears(within: 5), "Back on the Play tab")
    }

    /// Double or Nothing: Bank after dart 1, undo the bank, then risk the pot on a double.
    @MainActor
    func testDoubleOrNothing() throws {
        launch()
        start("Double or Nothing")
        let bank = app.buttons["Bank"]
        XCTAssertTrue(bank.appears(within: 3) && !bank.isEnabled, "No bank before dart 1")
        app.buttons["20"].tap()
        XCTAssertTrue(bank.isEnabled, "Bank after dart 1")
        bank.tap()
        XCTAssertTrue(element(labelBeginsWith: "Anna banks 20").appears(within: 3), "The bank message shows")
        app.buttons["Undo"].tap()
        XCTAssertTrue(element(labelBeginsWith: "Undid Bank").appears(within: 3), "Undo removes the bank first")
        for key in ["Double", "Double 5"] { app.buttons[key].tap() }
        XCTAssertTrue(element(labelBeginsWith: "Anna, pot 40").appears(within: 3), "The double doubles the pot")
        bank.tap()
        app.buttons["19"].tap()
        shot("6-double-or-nothing")
        app.buttons["3"].tap()
        XCTAssertTrue(element(labelBeginsWith: "Bust – Erik loses the pot").appears(within: 3), "A miss of the double loses the pot")
        discard()
    }
}
