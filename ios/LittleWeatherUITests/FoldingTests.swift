import XCTest

/// Opens and closes a folding iPhone while the app is in use. Skipped on phones without a hinge.
@MainActor
final class FoldingTests: AppTest {
    /// Only Xcode 27.3 and later know the hinge, so it is asked for by name.
    private func fold(to degrees: Double) throws {
        let device = XCUIDevice.shared
        guard device.responds(to: NSSelectorFromString("hinge")), let hinge = device.value(forKey: "hinge") as? NSObject else { throw XCTSkip("this phone doesn't fold") }
        // simulators before iOS 27.3 have a hinge but refuse to move it
        var refused = false
        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        options.issueMatcher = { issue in
            refused = issue.compactDescription.contains("unsupported on this device")
            return refused
        }
        XCTExpectFailure("this simulator can't be folded", options: options) { hinge.setValue(degrees * .pi / 180, forKey: "angle") }
        if refused { throw XCTSkip("this simulator can't be folded") }
        sleep(5)
    }

    func testOpeningAndClosing() throws {
        try fold(to: 0)
        open()
        see("Tokyo", 120) // a folding simulator takes minutes to wake up
        func look(_ pose: String) {
            print("FOLD", pose, app.windows.firstMatch.frame, XCUIScreen.main.screenshot().image.size)
            for name in ["Today", "Week", "Places"] {
                tab(name)
                sleep(4)
                picture("\(pose)-\(name.lowercased())")
                staysOnScreen("\(name) when \(pose)")
            }
        }
        look("closed")
        choose("Marfa")
        see("Marfa")
        curve.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.4)).tap()
        let picked = clock.label
        try fold(to: 180)
        see("Marfa")
        XCTAssertEqual(clock.label, picked, "opening the phone loses the picked hour")
        look("open")
        try fold(to: 110)
        look("half-open")
        try fold(to: 0)
        tab("Today")
        see("Marfa")
        look("closed-again")
        // and once in the middle of something
        tab("Today")
        app.buttons["Play day"].tap()
        try fold(to: 180)
        XCTAssertTrue(app.buttons["Play day"].waitForExistence(timeout: 60), "the day never finishes")
        see("Marfa")
        picture("opened-while-playing")
    }
}
