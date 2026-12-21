import XCTest

/// Drives the real app in the simulator: a new learner's first lesson and a checkpoint from start to
/// finish, then every main screen. Also takes the App Store screenshots when SCREENSHOT_DIR is set.
final class DeuxMilleUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = ["-uitest"] + arguments
        app.launch()
    }

    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.8)
        let url = URL(fileURLWithPath: dir).appendingPathComponent(name + ".png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
    }

    private func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }

    /// Answers whatever is on screen until the summary appears. Returns the number of answers given.
    @discardableResult
    private func playToEnd(shots: [String: String] = [:]) -> Int {
        var taken: Set<String> = [], steps = 0
        for _ in 0..<700 {
            if button("done").exists { return steps }
            for (title, name) in shots where !taken.contains(title) && app.staticTexts[title].exists {
                taken.insert(title)
                shot(name)
            }
            if button("skip-speaking").exists && !button("continue").exists { button("skip-speaking").tap(); steps += 1; continue }
            if button("continue").exists { press(button("continue")); steps += 1; continue }
            if button("correct").exists { press(button("correct")); steps += 1; continue }
            if button("check").exists && button("check").isEnabled { press(button("check")); steps += 1; continue }
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTFail("The session never finished. On screen: \(app.debugDescription)")
        return steps
    }

    private func press(_ element: XCUIElement) {
        if !element.isHittable { app.swipeUp() }
        if element.exists { element.tap() }
    }

    func testFirstLessonFromOnboardingToSummary() {
        launch()
        let next = button("onboarding-next")
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        shot("0-welcome")
        for _ in 0..<3 { next.tap() }

        let step = button("current-step")
        XCTAssertTrue(step.waitForExistence(timeout: 10))
        step.tap()
        XCTAssertTrue(button("start").waitForExistence(timeout: 5))
        button("start").tap()
        XCTAssertTrue(button("continue").waitForExistence(timeout: 10))
        XCTAssertGreaterThan(playToEnd(), 20)
        XCTAssertTrue(app.staticTexts["Lesson complete"].exists)
        button("done").tap()

        // The next lesson is open and the five words are recorded.
        XCTAssertTrue(button("current-step").waitForExistence(timeout: 5))
        XCTAssertEqual(button("current-step").label, "Lesson 2")
        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.staticTexts["5"].waitForExistence(timeout: 5) || app.otherElements["5, words learned"].exists
                      || app.staticTexts["5, words learned"].exists)
    }

    func testTestingOutJumpsAhead() {
        launch("-demo")
        XCTAssertTrue(button("current-step").waitForExistence(timeout: 20))
        let jump = app.buttons["Test out up to here"].firstMatch
        for _ in 0..<6 where !(jump.exists && jump.isHittable) { app.swipeUp() }
        jump.tap()
        app.buttons["Take the test"].firstMatch.tap()
        XCTAssertGreaterThan(playToEnd(), 20)
        XCTAssertTrue(app.staticTexts["You jumped past unit 8"].exists)
        button("done").tap()
        XCTAssertTrue(button("current-step").waitForExistence(timeout: 5))
        XCTAssertEqual(button("current-step").label, "Lesson 1")
    }

    func testMainScreens() {
        launch("-demo")
        XCTAssertTrue(button("current-step").waitForExistence(timeout: 20))
        shot("1-path")
        button("current-step").tap()
        XCTAssertTrue(button("start").waitForExistence(timeout: 5))
        button("start").tap()
        XCTAssertTrue(button("continue").waitForExistence(timeout: 10))
        shot("2-new-word")
        playToEnd(shots: ["Say this in French": "5-build", "Complete the sentence": "4-blank",
                          "Match the pairs": "6-match", "Say this word": "7-speak"])
        shot("8-summary")
        button("done").tap()

        app.tabBars.buttons["Practice"].tap()
        XCTAssertTrue(app.staticTexts["French sounds"].waitForExistence(timeout: 5))
        shot("9-practice")
        app.staticTexts["Listening"].tap()
        XCTAssertGreaterThan(playToEnd(shots: ["Which one did you hear?": "3-listen"]), 3)
        button("done").tap()
        XCTAssertTrue(app.staticTexts["French sounds"].waitForExistence(timeout: 5))
        app.staticTexts["French sounds"].tap()
        XCTAssertTrue(app.navigationBars["French sounds"].waitForExistence(timeout: 5))
        shot("10-sounds")

        app.tabBars.buttons["Words"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("pain")
        let row = app.staticTexts["le pain"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["Memory hook"].waitForExistence(timeout: 5))
        shot("11-word")

        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.navigationBars["Progress"].waitForExistence(timeout: 5))
        shot("12-progress")
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        shot("13-settings")
    }
}
