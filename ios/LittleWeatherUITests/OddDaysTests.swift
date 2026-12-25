import XCTest

/// Days on which something is unusual: the connection, the weather, the language, or the person.
@MainActor
final class OddDaysTests: AppTest {
    override func tearDown() async throws { try? connect(true) }

    func testWithoutAConnectionFromTheStart() throws {
        try connect(false)
        open(sample: false)
        see("Tokyo")
        let retry = app.buttons["Sample forecast · Retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 40), "nothing says that the forecast is made up")
        picture("offline-first-time")
        retry.tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 40))
        tab("Places")
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        picture("offline-places")
        app.buttons["Add a place"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Oslo")
        XCTAssertTrue(text("Search can’t reach").waitForExistence(timeout: 40))
        picture("offline-search")
        leaveSearch()
        try connect(true)
        tab("Today")
        retry.tap()
        XCTAssertTrue(retry.waitForNonExistence(timeout: 40), "still made up after the connection came back")
        picture("online-again")
    }

    func testReopeningWithoutAConnection() throws {
        try connect(true)
        open(sample: false)
        // reopening shows the last place chosen, which another test may have changed
        choose("Tokyo")
        see("Tokyo", 10)
        XCTAssertTrue(clock.waitForExistence(timeout: 40))
        sleep(6) // all places have to be in before they are kept
        XCTAssertFalse(app.buttons["Sample forecast · Retry"].exists)
        let before = temperature
        try connect(false)
        open(sample: false, fresh: false)
        XCTAssertTrue(clock.waitForExistence(timeout: 5), "the last forecast isn't there at once")
        XCTAssertEqual(temperature, before)
        sleep(6)
        XCTAssertEqual(temperature, before)
        XCTAssertFalse(app.buttons["Sample forecast · Retry"].exists)
        picture("reopened-offline")
    }

    func testExtremeWeatherAndLongNames() throws {
        try connect(false)
        let days: [(name: String, scenery: String, fahrenheit: Bool, weather: [String: Double], shows: String)] = [
            ("Vostok Station", "alpine", true, ["temp": -89.2, "code": 75, "snow": 3, "precip": 3, "depth": 60, "cloud": 1, "wind": 140], "−129 degrees"),
            ("Furnace Creek", "desert", true, ["temp": 56.7, "wind": 95], "134 degrees"),
            ("Longyearbyen", "alpine", false, ["temp": -12.4], "−12 degrees"),
            ("Llanfairpwllgwyngyllgogerychwyrndrobwllllantysiliogogogoch", "coast", false, ["temp": 11, "code": 95, "precip": 22, "cloud": 1, "wind": 80], "11 degrees"),
        ]
        for (i, d) in days.enumerated() {
            try open(at: d.name, scenery: d.scenery, fahrenheit: d.fahrenheit, hoursAgo: Double(i) * 30 + 3.5, d.weather)
            see(d.name)
            XCTAssertEqual(temperature, d.shows)
            let notice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Updated'")).firstMatch
            XCTAssertTrue(notice.waitForExistence(timeout: 40), "nothing says that the forecast is old")
            XCTAssertEqual(notice.label, ["Updated 3 hours ago · Retry", "Updated 33 hours ago · Retry", "Updated 2 days ago · Retry", "Updated 3 days ago · Retry"][i])
            for name in ["Today", "Week", "Places"] {
                tab(name)
                sleep(3)
                picture("extreme-\(i + 1)-\(name.lowercased())")
                staysOnScreen("\(name) of \(d.name)")
            }
        }
    }

    func testRefusingTheLocation() {
        app.resetAuthorizationStatus(for: .location)
        open()
        see("Tokyo")
        tab("Places")
        app.buttons["Add a place"].tap()
        let locate = app.buttons["Use my location"]
        XCTAssertTrue(locate.waitForExistence(timeout: 5))
        locate.tap()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 10), "it never asks")
        ask.tap()
        XCTAssertTrue(text("Your location isn’t available").waitForExistence(timeout: 20))
        XCTAssertTrue(locate.isEnabled)
        picture("location-refused")
        locate.tap()
        XCTAssertTrue(text("Your location isn’t available").waitForExistence(timeout: 20), "the second time")
        app.buttons["Cancel"].firstMatch.tap()
        tab("Today")
        see("Tokyo")
        app.resetAuthorizationStatus(for: .location)
    }

    /// The app is in English everywhere, but phones bring their own digits, calendars and writing direction.
    func testOtherLanguagesAndCalendars() {
        for (language, region) in [("ar", "ar_EG"), ("he", "he_IL"), ("ja", "\"ja_JP@calendar=japanese\""), ("th", "\"th_TH@calendar=buddhist;numbers=thai\""), ("fa", "fa_IR"), ("de", "de_DE")] {
            open(language: language, region: region)
            see("Tokyo")
            XCTAssertTrue(clock.waitForExistence(timeout: 5), "no clock in \(language)")
            XCTAssertNotNil(clock.label.range(of: "[0-9]+:[0-9]{2} [AP]M", options: .regularExpression), "\(language) shows \(clock.label)")
            XCTAssertNotNil(temperature.range(of: "^−?[0-9]+ degrees$", options: .regularExpression), "\(language) shows \(temperature)")
            staysOnScreen("Today in \(language)")
            tab("Week")
            let today = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "[A-Z][a-z]+day: .*, high −?[0-9]+, low −?[0-9]+"))
            XCTAssertTrue(today.firstMatch.waitForExistence(timeout: 5), "no days in \(language)")
            XCTAssertEqual(today.count, 7, language)
            staysOnScreen("Week in \(language)")
            sleep(2)
            picture("language-\(language)")
        }
    }

    func testPullingToRefresh() throws {
        try? connect(true)
        open(sample: false)
        XCTAssertTrue(clock.waitForExistence(timeout: 40))
        tab("Places")
        XCTAssertTrue(card("Tokyo").waitForExistence(timeout: 5))
        for _ in 0..<2 {
            let top = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            top.press(forDuration: 0.05, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)))
            sleep(3)
        }
        picture("pulled")
        XCTAssertTrue(card("Tokyo").isHittable)
        XCTAssertFalse(card("Tokyo").label.contains("Loading"))
    }

    /// The app stays upright, and keeps working when the phone turns, goes dark or is left alone.
    func testTurningThePhoneAndLeavingItOpen() {
        open()
        see("Tokyo")
        let first = clock.label, began = Date.now
        for (i, way) in [UIDeviceOrientation.landscapeLeft, .portraitUpsideDown, .landscapeRight, .portrait].enumerated() {
            XCUIDevice.shared.orientation = way
            sleep(2)
            let window = app.windows.firstMatch.frame
            XCTAssertLessThan(window.width, window.height, "it turns with the phone")
            XCTAssertTrue(app.tabBars.buttons["Week"].isHittable)
            if i == 0 { picture("phone-sideways") }
        }
        XCUIDevice.shared.appearance = .dark
        sleep(3)
        picture("dark-while-open")
        tab("Places")
        sleep(1)
        picture("dark-while-open-places")
        XCUIDevice.shared.appearance = .light
        tab("Today")
        sleep(UInt32(max(1, 125 - Date.now.timeIntervalSince(began))))
        XCTAssertNotEqual(clock.label, first, "after two minutes it still shows the same time")
    }

    /// Someone small gets hold of the phone.
    func testRandomTaps() {
        open()
        see("Tokyo")
        var seed: UInt64 = 2026, done: [String] = []
        func random(_ n: Int) -> Int { // the same taps every time
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(n))
        }
        let window = app.windows.firstMatch, springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func spot() -> CGVector { CGVector(dx: 0.03 + Double(random(94)) / 100, dy: 0.07 + Double(random(88)) / 100) }
        for step in 1...110 {
            let a = spot(), b = spot(), from = window.coordinate(withNormalizedOffset: a)
            switch random(10) {
            case 0: done.append("drag \(a) \(b)"); from.press(forDuration: 0.03, thenDragTo: window.coordinate(withNormalizedOffset: b))
            case 1: done.append("double tap \(a)"); from.doubleTap()
            case 2: done.append("press \(a)"); from.press(forDuration: 0.7)
            case 3:
                let name = ["Today", "Week", "Places"][random(3)]
                done.append(name)
                if app.tabBars.buttons[name].exists, app.tabBars.buttons[name].isHittable { tab(name) }
            default: done.append("tap \(a)"); from.tap()
            }
            if step % 10 == 0 {
                if springboard.alerts.firstMatch.exists { springboard.alerts.buttons.firstMatch.tap() }
                guard app.state == .runningForeground else {
                    XCTAssertNotEqual(app.state, .notRunning, "it crashed after: \(done.suffix(12))")
                    app.activate()
                    continue
                }
            }
        }
        XCTAssertEqual(app.state, .runningForeground, "after: \(done.suffix(12))")
        picture("after-random-taps")
        app.activate()
        for _ in 0..<3 where !app.tabBars.buttons["Today"].isHittable { // a sheet or a menu may still be open
            if app.buttons["Cancel"].firstMatch.exists { app.buttons["Cancel"].firstMatch.tap() } else { window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
            sleep(1)
        }
        tab("Today")
        XCTAssertTrue(clock.waitForExistence(timeout: 10), "it no longer works")
    }

    /// Prints how much memory the app holds after going round the places again and again.
    func testGoingRoundThePlaces() {
        open()
        see("Tokyo")
        let options = XCTMeasureOptions()
        options.iterationCount = 4
        measure(metrics: [XCTMemoryMetric(application: app)], options: options) {
            for place in ["Zermatt", "Peggy’s Cove", "Marfa", "Tokyo"] {
                choose(place)
                see(place, 10)
                usleep(600_000)
            }
        }
    }
}
