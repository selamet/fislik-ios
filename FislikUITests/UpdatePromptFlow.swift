import XCTest

final class UpdatePromptFlow: XCTestCase {
    func testSheetThenBannerThenSnooze() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset", "-demo", "client", "-appearance", "light", "-fakeUpdate", "9.9"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Fişlik güncellendi"].waitForExistence(timeout: 15))
        // Drag the sheet down to dismiss it without snoozing.
        let title = app.staticTexts["Fişlik güncellendi"]
        let start = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))

        let snooze = app.descendants(matching: .button).matching(NSPredicate(format: "label == %@", "Daha sonra hatırlat")).firstMatch
        XCTAssertTrue(snooze.waitForExistence(timeout: 15))
        snooze.tap()
        XCTAssertTrue(snooze.waitForNonExistence(timeout: 3))
    }
}
