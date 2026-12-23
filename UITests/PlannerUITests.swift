import XCTest

@MainActor
final class PlannerUITests: XCTestCase {
    private func launch(skip: Bool = true, language: String = "en") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_US" : "ru_RU",
        ]
        app.launch()
        if skip { tap(app.buttons["skipIntro"]) }
        return app
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Missing \(element)")
        element.tap()
    }

    private func typeTitle(_ value: String, app: XCUIApplication) {
        let field = app.descendants(matching: .any)["title"].firstMatch
        tap(field)
        field.typeText(value)
        tap(app.buttons["save"])
    }

    func testOnboarding() {
        let app = launch(skip: false)
        tap(app.textFields["introName"])
        app.textFields["introName"].typeText("Polina")
        for _ in 0..<4 { tap(app.buttons["introNext"]) }
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Polina")).firstMatch.exists)
    }

    func testTaskLifecycle() {
        let app = launch()
        tap(app.buttons["quickAdd"])
        typeTitle("Read", app: app)
        let row = app.buttons["complete.Read"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        tap(app.staticTexts["Read"].firstMatch)
        typeTitle(" more", app: app)
        let completion = app.buttons["complete.Read more"]
        tap(completion)
        XCTAssertTrue(completion.label.contains("Reopen"))
        tap(completion)
        XCTAssertTrue(completion.label.contains("Complete"))
    }

    func testHabit() {
        let app = launch()
        tap(app.tabBars.buttons["Plan"])
        tap(app.descendants(matching: .any)["open.habit"].firstMatch)
        tap(app.buttons["add.habit"])
        typeTitle("Walk", app: app)
        tap(app.buttons["Add Walk"])
        XCTAssertTrue(app.buttons["Reset count Walk"].waitForExistence(timeout: 5))
    }

    func testTabsAndFormat() {
        let app = launch()
        tap(app.tabBars.buttons["Calendar"])
        XCTAssertTrue(app.segmentedControls.firstMatch.waitForExistence(timeout: 5))
        tap(app.tabBars.buttons["Progress"])
        XCTAssertTrue(app.navigationBars["Progress"].waitForExistence(timeout: 5))
        tap(app.tabBars.buttons["Profile"])
        tap(app.descendants(matching: .any)["calendarSettings"].firstMatch)
        let toggle = app.switches["clockFormat"].firstMatch
        let old = toggle.value as? String
        tap(toggle)
        XCTAssertNotEqual(toggle.value as? String, old)
    }

    func testPalette() {
        let app = launch()
        tap(app.tabBars.buttons["Profile"])
        tap(app.descendants(matching: .any)["themes"].firstMatch)
        let target = app.buttons["theme.Ocean"]
        for _ in 0..<5 where !target.isHittable { app.swipeUp() }
        tap(target)
        XCTAssertTrue(target.isSelected)
    }

    func testRussianAndAccessibility() throws {
        let app = launch(language: "ru")
        XCTAssertTrue(app.tabBars.buttons["Сегодня"].waitForExistence(timeout: 8))
        try app.performAccessibilityAudit(for: [.elementDetection, .sufficientElementDescription])
    }
}
