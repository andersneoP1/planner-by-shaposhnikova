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

    // Only take screenshots in ephemeral UI tests with synthetic content.
    private func capture(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    private func typeTitle(_ value: String, app: XCUIApplication) {
        let field = app.descendants(matching: .any)["title"].firstMatch
        tap(field)
        field.typeText(value)
        tap(app.buttons["save"])
    }

    func testOnboarding() {
        let app = launch(skip: false)
        XCTAssertTrue(app.textFields["introName"].waitForExistence(timeout: 8))
        capture("01-Welcome")
        tap(app.textFields["introName"])
        app.textFields["introName"].typeText("Polina")
        for _ in 0..<4 { tap(app.buttons["introNext"]) }
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 8))
        capture("02-Today")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Polina")).firstMatch.exists)
    }

    func testTaskLifecycle() {
        let app = launch()
        tap(app.buttons["quickAdd"])
        typeTitle("Read", app: app)
        let row = app.buttons["complete.Read"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture("03-Task")
        let review = app.buttons["dayReview"]
        let plus = app.buttons["quickAdd"]
        XCTAssertTrue(review.isHittable)
        if app.frame.height >= 900 {
            XCTAssertLessThanOrEqual(review.frame.maxY, plus.frame.minY)
        }
        // SwiftUI exposes the whole row label, including an optional date, on its edit button.
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Read")).firstMatch)
        let title = app.textFields["title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        capture("10-Editor")
        XCTAssertEqual(title.value as? String, "Read")
        // Focus at the end in one tap; a second tap can open the system edit menu.
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20))
        title.typeText(" more")
        // Wait for the accessibility snapshot to include the edit before requesting a save.
        let changed = app.textFields.matching(identifier: "title")
            .matching(NSPredicate(format: "value == %@", "Read more")).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 20))
        XCTAssertEqual(title.value as? String, "Read more")
        tap(app.buttons["save"])
        let completion = app.buttons["complete.Read more"]
        tap(completion)
        let reopened = app.buttons.matching(NSPredicate(format: "label == %@", "Reopen Read more")).firstMatch
        tap(reopened)
        let undone = app.buttons.matching(NSPredicate(format: "label == %@", "Complete Read more")).firstMatch
        XCTAssertTrue(undone.waitForExistence(timeout: 8))
    }

    func testHabit() {
        let app = launch()
        tap(app.tabBars.buttons["Plan"])
        XCTAssertTrue(app.descendants(matching: .any)["open.habit"].firstMatch.waitForExistence(timeout: 8))
        capture("04-Plan")
        tap(app.descendants(matching: .any)["open.habit"].firstMatch)
        tap(app.buttons["add.habit"])
        typeTitle("Walk", app: app)
        tap(app.buttons["Add Walk"])
        XCTAssertTrue(app.buttons["Reset count Walk"].waitForExistence(timeout: 5))
    }

    func testTabsAndFormat() throws {
        let app = launch()
        tap(app.tabBars.buttons["Calendar"])
        XCTAssertTrue(app.segmentedControls.firstMatch.waitForExistence(timeout: 5))
        capture("05-Calendar")
        tap(app.tabBars.buttons["Progress"])
        XCTAssertTrue(app.navigationBars["Progress"].waitForExistence(timeout: 5))
        capture("06-Progress")
        tap(app.tabBars.buttons["Profile"])
        XCTAssertTrue(app.descendants(matching: .any)["calendarSettings"].firstMatch.waitForExistence(timeout: 8))
        capture("07-Profile")
        tap(app.descendants(matching: .any)["calendarSettings"].firstMatch)
        let toggle = app.switches["clockFormat"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        let old = try XCTUnwrap(toggle.value as? String)
        XCTAssertTrue(["0", "1"].contains(old))
        // A Form may report the entire row as the switch. Tap the trailing control.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let expected = old == "1" ? "0" : "1"
        let changed = app.switches.matching(identifier: "clockFormat")
            .matching(NSPredicate(format: "value == %@", expected)).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 8))
        XCTAssertEqual(toggle.value as? String, expected)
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

    func testDarkAppearance() {
        let app = launch()
        tap(app.tabBars.buttons["Profile"])
        tap(app.descendants(matching: .any)["themes"].firstMatch)
        let midnight = app.buttons["theme.Midnight"]
        for _ in 0..<5 where !midnight.isHittable { app.swipeUp() }
        tap(midnight)
        XCTAssertTrue(midnight.isSelected)
        tap(app.tabBars.buttons["Today"])
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 8))
        capture("11-Dark")
    }

    func testFocusDial() {
        let app = launch()
        tap(app.buttons["dayFocus"])
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 8))
        capture("08-Focus")
        tap(app.buttons["Start"])
        tap(app.buttons["Pause"])
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 8))
    }

    func testRussianAndAccessibility() throws {
        let app = launch(language: "ru")
        XCTAssertTrue(app.tabBars.buttons["Сегодня"].waitForExistence(timeout: 8))
        // Keep the finished bloom in this reference shot. The animation is decorative
        // and deliberately has no accessibility element for XCTest to wait on.
        Thread.sleep(forTimeInterval: 2.6)
        capture("09-Russian")
        try app.performAccessibilityAudit(for: [.elementDetection, .sufficientElementDescription])
        tap(app.tabBars.buttons["Календарь"])
        XCTAssertTrue(app.segmentedControls.firstMatch.waitForExistence(timeout: 5))
        capture("12-Month")
    }
}
