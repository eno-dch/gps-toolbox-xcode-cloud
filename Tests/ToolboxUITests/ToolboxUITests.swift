import XCTest
import UIKit

final class ToolboxUITests: XCTestCase {
    @MainActor
    func testDashboardPutsSpeedFirstAndKeepsDetailsInTheSameTab() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.navigationBars["GPS Toolbox"].waitForExistence(timeout: 6))
        let speed = app.descendants(matching: .any)["dashboard-live-speed"].firstMatch
        XCTAssertTrue(speed.waitForExistence(timeout: 6))
        XCTAssertTrue(speed.isHittable)
        let sensors = app.descendants(matching: .any)["dashboard-sensors"].firstMatch
        XCTAssertTrue(sensors.waitForExistence(timeout: 6))
        if app.windows.firstMatch.frame.height >= 800 {
            XCTAssertTrue(sensors.isHittable, "A standard-height dashboard should show sensor details without scrolling.")
        }
        XCTAssertFalse(app.staticTexts["卫星诊断"].exists)

        let trips = app.buttons["行程"].firstMatch
        XCTAssertTrue(trips.waitForExistence(timeout: 6))
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertLessThan(trips.frame.midY, speed.frame.midY)
        } else {
            XCTAssertGreaterThan(trips.frame.midY, speed.frame.midY)
        }
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Dashboard"
        screenshot.lifetime = .keepAlways
        add(screenshot)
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
