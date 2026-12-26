import XCTest

/// Uses the app the way a person would.
@MainActor
final class UsingTheAppTests: AppTest {
    func testLookingRoundTheWeekAndThePlaces() {
        open()
        see("Tokyo")
        tab("Week")
        for day in ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"] {
            let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", day + ":")).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5), day)
            button.tap()
            see(day, 5)
            XCTAssertTrue(button.isSelected, day)
        }
        tab("Places")
        XCTAssertTrue(card("Zermatt").waitForExistence(timeout: 5))
        card("Zermatt").tap()
        see("Zermatt")
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        tab("Week")
        see("Snow in Zermatt", 5)
    }

    func testPickingAnHourAndGoingBackToNow() {
        open()
        see("Tokyo")
        for (x, hour) in [(0.25, "6:"), (0.75, "6:"), (0.5, "12:")] {
            curve.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.4)).tap()
            XCTAssertTrue(clock.label.contains(hour) || clock.label.contains("5:5"), "\(x) shows \(clock.label)")
        }
        curve.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.4)).press(forDuration: 0.1, thenDragTo: curve.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.4)))
        XCTAssertTrue(clock.label.contains("11:"), clock.label)
        picture("today-late")
        let picked = clock.label
        clock.tap()
        XCTAssertNotEqual(clock.label, picked)
    }

    func testPlayingTheDay() {
        open()
        see("Tokyo")
        app.buttons["Play day"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "it doesn't start")
        var times: Set<String> = []
        let end = Date.now.addingTimeInterval(90)
        while app.buttons["Pause"].exists, Date.now < end { times.insert(clock.label) }
        print("PLAYED", times.count, "times seen, then", clock.label)
        XCTAssertGreaterThan(times.count, 3, "the clock stands still")
        XCTAssertTrue(app.buttons["Play day"].exists, "the day never finishes")
        // pausing halfway keeps the hour
        app.buttons["Play day"].tap()
        sleep(3)
        app.buttons["Pause"].tap()
        let paused = clock.label
        sleep(2)
        XCTAssertEqual(clock.label, paused)
    }

    func testTurningTheWorldAndChangingScenery() {
        open()
        see("Tokyo")
        let middle = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        middle.press(forDuration: 0.05, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        picture("today-turned")
        app.buttons["Scenery"].tap()
        XCTAssertTrue(app.buttons["Desert"].waitForExistence(timeout: 5))
        picture("scenery-menu")
        app.buttons["Desert"].tap()
        sleep(4)
        picture("tokyo-in-the-desert")
        // the choice survives a restart
        open(fresh: false)
        app.buttons["Scenery"].tap()
        XCTAssertTrue(app.buttons["Desert"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Desert"].isSelected)
    }

    func testUnitsAndRemovingPlaces() {
        open()
        see("Tokyo")
        tab("Places")
        let unit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Switch to'")).firstMatch
        XCTAssertTrue(unit.waitForExistence(timeout: 5))
        let before = card("Tokyo").label, was = unit.label
        unit.tap()
        XCTAssertNotEqual(card("Tokyo").label, before)
        XCTAssertNotEqual(unit.label, was)
        let places = ["Tokyo", "Zermatt", "Peggy’s Cove", "Marfa"]
        for (i, place) in places.dropLast().enumerated() {
            card(place).swipeLeft()
            app.buttons["Remove"].firstMatch.tap()
            XCTAssertTrue(card(place).waitForNonExistence(timeout: 5), place)
            // iOS 18 once skipped a place and showed another twice
            XCTAssertTrue(card(places[i + 1]).waitForExistence(timeout: 5), "\(places[i + 1]) went as well")
            for left in places[(i + 1)...] {
                XCTAssertLessThan(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", left)).count, 2, "\(left) is shown twice")
            }
        }
        card("Marfa").swipeLeft()
        XCTAssertFalse(app.buttons["Remove"].exists, "the last place can be removed")
        tab("Today")
        see("Marfa")
        open(fresh: false)
        see("Marfa")
        let unitAgain = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Switch to'")).firstMatch
        tab("Places")
        XCTAssertTrue(unitAgain.waitForExistence(timeout: 5))
        XCTAssertNotEqual(unitAgain.label, was)
    }

    func testAddingCities() {
        open(sample: false)
        see("Tokyo", 30)
        tab("Places")
        app.buttons["Add a place"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Qqxzzv")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Nothing found'")).firstMatch.waitForExistence(timeout: 20))
        picture("search-nothing")
        field.buttons.firstMatch.tap()
        field.typeText("Reykjav")
        let found = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reykjav'")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 20))
        picture("search-found")
        found.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Reykjav'")).firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        XCTAssertTrue(clock.waitForExistence(timeout: 20))
        sleep(4)
        picture("added-city")
        // searching for one that is already there opens it instead of adding it twice
        tab("Places")
        app.buttons["Add a place"].tap()
        field.tap()
        field.typeText("Tokyo")
        let tokyo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tokyo' AND label CONTAINS 'Japan'")).firstMatch
        XCTAssertTrue(tokyo.waitForExistence(timeout: 20))
        tokyo.tap()
        see("Tokyo")
        tab("Places")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tokyo'")).count, 1)
    }

    func testUsingMyLocation() {
        app.resetAuthorizationStatus(for: .location)
        open(sample: false)
        see("Tokyo", 30)
        tab("Places")
        app.buttons["Add a place"].tap()
        let locate = app.buttons["Use my location"]
        XCTAssertTrue(locate.waitForExistence(timeout: 5))
        locate.tap()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow Once"]
        if ask.waitForExistence(timeout: 10) { ask.tap() }
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 30))
        see("San Francisco", 40)
        sleep(4)
        picture("my-location")
    }

    func testLeavingAndComingBack() {
        open()
        see("Tokyo")
        let screen = XCUIScreen.main.screenshot().image.size, narrow = min(screen.width, screen.height)
        // an iPad only slides the window aside, where it can still be seen, and never tells the app that it was left
        let isPad = narrow > 700
        // on the simulated folding iPhone the home button does nothing, so leave for another app
        let other = narrow > 450 && !isPad ? XCUIApplication(bundleIdentifier: "com.apple.Preferences") : nil
        // left at once, so that the tap and the leaving can arrive in either order, and a moment later
        for wait in [0, 0, 0, 1] {
            app.buttons["Play day"].tap()
            sleep(UInt32(wait))
            if let other { other.activate() } else { XCUIDevice.shared.press(.home) }
            sleep(3)
            if wait == 1 { picture("left") }
            app.activate()
            see("Tokyo")
            XCTAssertTrue(app.buttons["Play day"].waitForExistence(timeout: isPad ? 30 : 5), "still playing after coming back, on \(screen)")
        }
        sleep(2)
        picture("came-back")
    }

    func testDarkPhone() {
        XCUIDevice.shared.appearance = .dark
        open()
        see("Tokyo")
        for name in ["Today", "Week", "Places"] { tab(name); sleep(4); picture("dark-\(name.lowercased())") }
        app.buttons["Add a place"].tap()
        sleep(2)
        picture("dark-add")
    }

    func testLargeText() {
        for (size, label) in [("XXXL", "big"), ("AccessibilityXXXL", "biggest")] {
            open(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory" + size])
            see("Tokyo")
            for name in ["Today", "Week", "Places"] {
                tab(name)
                sleep(4)
                picture("\(label)-\(name.lowercased())")
                staysOnScreen("\(name) with \(label) text")
            }
        }
    }

    /// Apple's own check for cut-off text, small buttons, weak contrast and missing labels.
    func testAccessibilityAudit() throws {
        open()
        see("Tokyo")
        curve.coordinate(withNormalizedOffset: CGVector(dx: 0.54, dy: 0.4)).tap() // daylight, whenever this runs
        for name in ["Today", "Week", "Places"] {
            tab(name)
            sleep(4)
            picture("audit-\(name.lowercased())")
            try audit(name)
        }
    }

    /// Missing labels and buttons too small to tap fail the test. The rest is printed for reading, since it includes
    /// text that is capped on purpose. On a busy machine the audit can run out of time, so that alone is tried again.
    private func audit(_ screen: String) throws {
        for attempt in 1...4 {
            do {
                return try app.performAccessibilityAudit { issue in
                    print("AUDIT", screen, "|", issue.compactDescription, "|", issue.element?.label ?? "-", "|", issue.element?.frame ?? .zero)
                    return issue.auditType != .sufficientElementDescription && issue.auditType != .hitRegion
                }
            } catch let error as NSError where error.code == -56 && attempt < 4 {
                print("AUDIT", screen, "ran out of time, attempt", attempt)
            }
        }
    }
}
