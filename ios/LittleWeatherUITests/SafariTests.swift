import XCTest

/// Uses the web version in Safari. The workflow serves it on the Mac; skipped where that isn't so.
@MainActor
final class SafariTests: AppTest {
    private let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    private var page: XCUIElement { safari.webViews.firstMatch }
    private var pageClock: XCUIElement { page.buttons.matching(NSPredicate(format: "label MATCHES %@", "\\d+:\\d\\d [AP]M")).firstMatch }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
        safari.terminate() // or its keyboard may stay in front of the next test
    }

    func testTheWebVersion() throws {
        guard FileManager.default.fileExists(atPath: "/tmp/web-version") else { throw XCTSkip("no web version here") }
        safari.launch()
        safari.open(URL(string: "http://localhost:4173/")!)
        // the clock first: waiting for the name from the start never finds it in iOS 18, though it is there
        XCTAssertTrue(pageClock.waitForExistence(timeout: 90), "the page doesn't open, or has no weather")
        sleep(6)
        XCTAssertTrue(page.staticTexts["Tokyo"].firstMatch.waitForExistence(timeout: 30), "no name")
        picture("safari-today")

        // fingers rarely start exactly on the dot
        let day = page.sliders["Time of day"].firstMatch
        XCTAssertTrue(day.exists, "no curve")
        func at(_ x: Double) -> XCUICoordinate { day.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)) }
        let was = pageClock.label
        at(0.25).tap()
        sleep(1)
        if pageClock.label == was {
            // at first Safari's own tip covers the curve on some phones, and only leaves with its cross
            print("SETTINGS closing Safari's tip")
            safari.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -38, dy: -253)).tap()
            sleep(2)
            picture("safari-tip-closed")
            at(0.25).tap()
            sleep(1)
        }
        XCTAssertNotNil(pageClock.label.range(of: "^(5:5|6:0)\\d AM", options: .regularExpression), "a quarter in shows \(pageClock.label)")
        at(0.4).press(forDuration: 0.1, thenDragTo: at(0.9))
        XCTAssertNotNil(pageClock.label.range(of: "^9:[23]\\d PM", options: .regularExpression), "late shows \(pageClock.label)")
        sleep(3)
        picture("safari-late")
        page.buttons["Play day"].firstMatch.tap()
        let before = pageClock.label
        sleep(2)
        XCTAssertNotEqual(pageClock.label, before, "it doesn't play")
        page.buttons["Pause"].firstMatch.tap()

        for name in ["Week", "Places"] {
            page.buttons[name].firstMatch.tap()
            sleep(4)
            picture("safari-\(name.lowercased())")
        }
        page.buttons["Add a place"].firstMatch.tap()
        let field = page.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no search")
        field.tap()
        sleep(2)
        field.typeText("Oslo")
        let oslo = page.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Oslo'")).firstMatch
        XCTAssertTrue(oslo.waitForExistence(timeout: 20), "Oslo isn't found")
        picture("safari-search")
        oslo.tap()
        XCTAssertTrue(page.staticTexts["Oslo"].firstMatch.waitForExistence(timeout: 20))
        sleep(4)
        picture("safari-oslo")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(5)
        picture("safari-sideways")
        // an iPad on its side shows all three screens at once, without tabs
        let week = page.buttons["Week"].firstMatch
        XCTAssertTrue(!week.exists || week.isHittable)
        at(0.5).tap()
        XCTAssertNotNil(pageClock.label.range(of: "^(11:5|12:0)\\d [AP]M", options: .regularExpression), "sideways, noon shows \(pageClock.label)")
    }
}
