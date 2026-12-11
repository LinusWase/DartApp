import XCTest

/// The player profile, the board, the strategy, the achievements and the setup presets.
final class ProfileUITests: DartsUITestCase {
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
        XCTAssertTrue(games.appears(within: 20), "The profile loads")
        let high = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'All-Time High'")).firstMatch
        if !high.exists { app.swipeUp() }
        XCTAssertTrue(high.appears(within: 3), "The all-time high shows")
        screenshot(app, "\(prefix)-1-profile")
        app.swipeUp()
        screenshot(app, "\(prefix)-2-profile-more")
        app.swipeDown()
        sleep(1)
        // A slow drag without momentum: the rows of "Your Game" move to the middle of the screen.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))

        tapWhenReachable(app, app.buttons["profileConsistency"])
        XCTAssertTrue(app.staticTexts["What It Means"].firstMatch.appears(within: 5), "The consistency sheet opens")
        screenshot(app, "\(prefix)-3-consistency")
        app.buttons["Done"].tap()

        tapWhenReachable(app, app.buttons["profileRecords"])
        XCTAssertTrue(app.navigationBars["Records"].appears(within: 3))
        XCTAssertTrue(app.staticTexts["Highest Visit"].exists, "The first values show as records")
        screenshot(app, "\(prefix)-4-records")
        app.navigationBars.buttons.firstMatch.tap()

        tapWhenReachable(app, app.buttons["profileBoard"])
        let dartboard = app.descendants(matching: .any)["dartboard"]
        XCTAssertTrue(dartboard.appears(within: 3))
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
        XCTAssertTrue(games.appears(within: 20), "The profile loads")
        tapWhenReachable(app, app.buttons["profileStrategy"])
        XCTAssertTrue(app.navigationBars["Strategy"].appears(within: 3))
        let scoring = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Scoring Targets'")).firstMatch
        XCTAssertTrue(scoring.appears(within: 20), "The strategy loads")
        screenshot(app, "\(prefix)-1-strategy")
        app.swipeUp()
        screenshot(app, "\(prefix)-2-strategy-checkouts")
        app.navigationBars.buttons.firstMatch.tap()

        tapWhenReachable(app, app.buttons["profileRecords"])
        XCTAssertTrue(app.navigationBars["Records"].appears(within: 3))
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
        XCTAssertTrue(field.appears(within: 3))
        // Tap the end of the field, so that the delete keys clear the suggested name.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 60) + "Office 501\n")
        // Return saves. Wait until the sheet has closed: a tap during the animation does not open the menu.
        let sheetGone = expectation(for: NSPredicate(format: "exists == false"),
                                    evaluatedWith: app.navigationBars["Save as Preset"])
        wait(for: [sheetGone], timeout: 5)
        app.buttons["Presets"].firstMatch.tap()
        let office = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Office 501'")).firstMatch
        XCTAssertTrue(office.appears(within: 3), "The preset is in the menu")
        screenshot(app, "\(prefix)-4-presets")
        office.tap()
        tapWhenReachable(app, app.buttons["Start"])

        // Undo Last Visit: 2 darts of Anna go away together.
        XCTAssertTrue(app.buttons["Miss"].appears(within: 3))
        for key in ["Triple", "Triple 20", "5"] { app.buttons[key].tap() }
        app.buttons["More"].tap()
        app.buttons["Undo Last Visit"].tap()
        // The message is hidden from VoiceOver (an announcement tells it): check that both darts went away.
        XCTAssertFalse(app.buttons["Undo"].isEnabled, "No darts are left")
        screenshot(app, "\(prefix)-5-undo-visit")
        app.buttons["Leave game"].tap()
        app.buttons["Discard Game"].tap()
        let discard = app.alerts.buttons["Discard Game"]
        XCTAssertTrue(discard.appears(within: 3))
        discard.tap()
        XCTAssertTrue(app.staticTexts["New Game"].appears(within: 5), "Back on the Play tab")

        app.staticTexts["X01"].firstMatch.tap()
        app.buttons["Presets"].firstMatch.tap()
        app.buttons["Delete Preset"].tap()
        app.buttons["Office 501"].tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete Preset'")).firstMatch
        XCTAssertTrue(confirm.appears(within: 3), "The delete asks first")
        confirm.tap()

        app.tabBars.buttons["Settings"].tap()
        tapWhenReachable(app, app.buttons["Export CSV Tables"])
        screenshot(app, "\(prefix)-6-settings-csv")
    }
}
