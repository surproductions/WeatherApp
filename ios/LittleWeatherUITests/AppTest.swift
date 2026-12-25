import XCTest

/// What every test that uses the app needs. Pictures are attached for checking by eye.
@MainActor
class AppTest: XCTestCase {
    let app = XCUIApplication()

    private static var said = false

    override func setUp() async throws {
        if !Self.said {
            Self.said = true
            print("SETTINGS reduce motion:", UIAccessibility.isReduceMotionEnabled, "bold text:", UIAccessibility.isBoldTextEnabled, "more contrast:",
                  UIAccessibility.isDarkerSystemColorsEnabled, "less see-through:", UIAccessibility.isReduceTransparencyEnabled)
        }
        continueAfterFailure = true
        XCUIDevice.shared.appearance = .light
    }

    /// Starts the app. `fresh` hides anything saved by an earlier test.
    func open(_ extra: [String] = [], sample: Bool = true, fresh: Bool = true, language: String = "en", region: String = "en_US") {
        app.terminate()
        app.launchArguments = ["-demoSample", sample ? "YES" : "NO", "-AppleLanguages", "(\(language))", "-AppleLocale", region]
            + (fresh ? ["-saved", "none", "-forecasts", "none"] : []) + extra
        app.launch()
    }

    /// Starts the app as if this place and this weather, all week long, had been saved `hoursAgo`.
    func open(at name: String, scenery: String, fahrenheit: Bool, hoursAgo: Double, _ weather: [String: Double]) throws {
        func value(_ key: String, _ usual: Double) -> Double { weather[key] ?? usual }
        let temp = value("temp", 9), day = DateFormatter()
        day.calendar = Calendar(identifier: .gregorian)
        day.timeZone = .gmt
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        let hours: [[String: Any]] = (0..<168).map {
            ["clock": $0 % 24, "temp": temp, "feels": temp - 9, "prob": 10, "precip": value("precip", 0), "snow": value("snow", 0),
             "depth": value("depth", 0), "code": Int(value("code", 0)), "cloud": value("cloud", 0), "wind": value("wind", 9)]
        }
        let days: [[String: Any]] = (0..<7).map {
            ["date": day.string(from: .now.addingTimeInterval(Double($0) * 86400)), "code": Int(value("code", 0)), "max": temp + 2, "min": temp - 7,
             "precip": value("precip", 0) * 24, "snow": value("snow", 0) * 24]
        }
        let loaded = Date.now.timeIntervalSinceReferenceDate - hoursAgo * 3600
        let forecast: [String: Any] = ["isSample": false, "offset": 0, "loaded": loaded, "hours": hours, "days": days]
        let place: [String: Any] = ["id": "x", "name": name, "region": "", "lat": 48, "lon": 0, "scenery": scenery]
        /// Launch arguments are read as property lists, in which <0a1b> is data.
        func data(_ json: Any) throws -> String { "<" + (try JSONSerialization.data(withJSONObject: json)).map { String(format: "%02x", $0) }.joined() + ">" }
        open(["-saved", try data(["places": [place], "current": "x", "fahrenheit": fahrenheit]), "-forecasts", try data(["x": forecast])], sample: false, fresh: false)
    }

    /// Cuts or restores the connection to the weather service. The workflow does the work, since a simulator shares its Mac's connection.
    func connect(_ on: Bool) throws {
        let want = on ? "on" : "off"
        guard FileManager.default.fileExists(atPath: "/tmp/network-is") else { throw XCTSkip("nothing here to cut the connection") }
        try want.write(toFile: "/tmp/network", atomically: true, encoding: .utf8)
        for _ in 0..<240 { // usually a second or two, but a busy Mac takes its time
            if (try? String(contentsOfFile: "/tmp/network-is", encoding: .utf8))?.contains(want) == true { return }
            usleep(500_000)
        }
        XCTFail("the connection doesn't go \(want)")
    }

    func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func see(_ text: String, _ seconds: Double = 15, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: seconds), "“\(text)” isn't on screen", file: file, line: line)
    }
    /// Nothing may stick out at the sides.
    func staysOnScreen(_ what: String) {
        let window = app.windows.firstMatch.frame.insetBy(dx: -1, dy: 0)
        for text in app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex where text.exists {
            let frame = text.frame
            if frame.isEmpty { continue }
            XCTAssertTrue(frame.minX >= window.minX && frame.maxX <= window.maxX, "\(what): “\(text.label)” sticks out, \(frame)")
        }
    }
    func tab(_ name: String) { app.tabBars.buttons[name].tap() }
    func card(_ place: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", place)).firstMatch }
    /// Opens a place from the list, which small phones have to scroll for.
    func choose(_ place: String) {
        tab("Places")
        for up in [true, true, false, false, false] {
            if card(place).exists, card(place).isHittable { break }
            if up { app.swipeUp() } else { app.swipeDown() }
        }
        card(place).tap()
    }
    /// Closes the search while typing: first with the button beside the field, a cross since iOS 26, and then with Cancel.
    func leaveSearch() {
        let field = app.searchFields.firstMatch, y = field.frame.midY
        app.buttons.allElementsBoundByIndex.filter { abs($0.frame.midY - y) < 24 && $0.isHittable }.max { $0.frame.maxX < $1.frame.maxX }?.tap()
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 5), "the search doesn't end")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "the search doesn't close")
    }
    func text(_ start: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
    /// The button that shows the time, such as "3:30 PM".
    var clock: XCUIElement { app.buttons.matching(NSPredicate(format: "label MATCHES %@", ".*\\d+:\\d\\d [AP]M.*")).firstMatch }
    var curve: XCUIElement { app.descendants(matching: .any)["Time of day"].firstMatch }
    /// The temperature now, which is read out as "12 degrees".
    var temperature: String { app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "−?\\d+ degrees")).firstMatch.label }
}
