import XCTest

final class ToolboxUITests: XCTestCase {
    @MainActor
    func testDashboardShowsUnavailableSatelliteDataBeforePermission() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.navigationBars["GPS Toolbox"].waitForExistence(timeout: 6))
        let notice = app.staticTexts["卫星分布、频段和信号强度不可用。"]
        if !notice.isHittable { app.swipeUp() }
        XCTAssertTrue(notice.waitForExistence(timeout: 6))
    }

    @MainActor
    func testSpeedometerOpensAndSelectsAirplaneMode() {
        let app = XCUIApplication()
        app.launch()

        let toggle = app.buttons["open-speedometer"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 6))
        toggle.tap()

        let airplane = app.segmentedControls.buttons["飞机"]
        XCTAssertTrue(airplane.waitForExistence(timeout: 6))
        airplane.tap()
        XCTAssertTrue(airplane.isSelected)
        let close = app.buttons["close-speedometer"]
        XCTAssertTrue(close.exists)
        close.tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 6))
    }
}
