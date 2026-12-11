import XCTest

/// The shared setup and helpers of the UI tests. Each subclass is one group of tests.
/// The test runner can run the subclasses in parallel, each on its own simulator clone.
/// Set `TEST_RUNNER_SCREENSHOT_DIR` to save the screenshots as PNG files.
class DartsUITestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Opens the filter sheet of the Stats tab, selects a game type and closes the sheet.
    @MainActor
    func selectStatsGameType(_ app: XCUIApplication, _ title: String) {
        let filters = app.buttons["Filters"]
        XCTAssertTrue(filters.appears(within: 5))
        filters.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Game'")).firstMatch.tap()
        let option = app.buttons[title].firstMatch
        XCTAssertTrue(option.appears(within: 3))
        option.tap()
        app.buttons["Done"].tap()
    }

    /// Taps the element when it exists. Before the tap, it swipes (at most 25 times) until the element is
    /// hittable and in the upper 70 % of the screen, so that a bottom bar (for example Start) does not cover it.
    /// Does nothing if the element is not found after the swipes.
    @MainActor
    func tapWhenReachable(_ app: XCUIApplication, _ element: XCUIElement, timeout: TimeInterval = 3) {
        var tries = 0
        // A lazy list makes a row only when it scrolls into view.
        while !element.appears(within: tries == 0 ? timeout : 0.5), tries < 25 {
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

    /// Waits before a screenshot, so that a load or an animation can finish. Waits only when
    /// `TEST_RUNNER_SCREENSHOT_DIR` is set, because a normal test run saves no PNG files.
    @MainActor
    func pauseForScreenshot(_ seconds: UInt32) {
        if ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] != nil { sleep(seconds) }
    }

    @MainActor
    func screenshot(_ app: XCUIApplication, _ name: String) {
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

extension XCUIElement {
    /// Returns true when the element exists, or when it starts to exist before the timeout.
    /// In the test log, `waitForExistence(timeout:)` checked first after about 1 s, also when the element existed already.
    /// This function checks at once, so each step of a test is faster.
    @MainActor
    func appears(within timeout: TimeInterval) -> Bool {
        exists || waitForExistence(timeout: timeout)
    }
}
