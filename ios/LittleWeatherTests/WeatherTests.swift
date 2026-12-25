import SceneKit
import SwiftUI
import XCTest
@testable import LittleWeather

final class WeatherTests: XCTestCase {
    private func forecast(_ codes: [Int], wind: Double = 5) -> Forecast {
        Forecast(isSample: false, offset: 0, hours: codes.enumerated().map {
            Hour(clock: $0 % 24, temp: 15, feels: 15, prob: 0, precip: 0, snow: 0, depth: 0, code: $1, cloud: 0.1, wind: wind)
        }, days: [])
    }

    func testOutlook() {
        XCTAssertEqual(forecast([0, 0, 0, 0, 0, 61, 61]).outlook(from: 0).fact, "Rain from 5 AM")
        XCTAssertEqual(forecast([61, 61, 61, 0]).outlook(from: 0).fact, "Rain until 3 AM")
        XCTAssertEqual(forecast([0, 0], wind: 70).outlook(from: 0).fact, "Gale coming")
        XCTAssertEqual(forecast([0, 0]).outlook(from: 0).tip, "No umbrella needed.")
        // the service can give a high chance of rain while no hour is wet
        var maybe = forecast([0, 0, 0])
        maybe.hours[2].prob = 100
        XCTAssertEqual(maybe.outlook(from: 0).fact, "Rain possible from 2 AM")
        XCTAssertEqual(maybe.outlook(from: 0).tip, "Take the umbrella.")
    }

    /// Words, numbers and picture must tell the same story.
    func testWhatFallsIsSaidAndShown() {
        var f = Forecast.sample(for: Place.defaults[0])
        f.hours[12].code = 73; f.hours[12].prob = 2; f.hours[12].cloud = 0
        f.hours[13].code = 3; f.hours[13].prob = 40; f.hours[13].temp = 9; f.hours[13].precip = 1
        XCTAssertEqual(f.hours[12].wetness, "Snow")
        XCTAssertEqual(f.hours[13].wetness, "40% chance of rain")
        let snowing = SceneState(Place.defaults[0], f, day: 0, hour: 12), dry = SceneState(Place.defaults[0], f, day: 0, hour: 13)
        XCTAssertGreaterThan(snowing.snow, 0)
        XCTAssertGreaterThanOrEqual(snowing.cloud, 0.6, "snow out of a blue sky")
        XCTAssertEqual(dry.rain + dry.snow, 0)
    }

    func testFinishedDaysAreDropped() throws {
        let start = Date(timeIntervalSince1970: 1_798_167_600), f = Forecast.sample(for: Place.defaults[0], now: start) // Christmas noon in Tokyo
        XCTAssertEqual(f.fromToday(start.addingTimeInterval(12 * 3600 - 60))?.days.count, 7)
        let next = try XCTUnwrap(f.fromToday(start.addingTimeInterval(12 * 3600)))
        XCTAssertEqual(next.days.first?.date, "2026-12-26")
        XCTAssertEqual(next.hours.count, 144)
        XCTAssertEqual(next.hours[0].temp, f.hours[24].temp)
        XCTAssertNil(f.fromToday(start.addingTimeInterval(7 * 86400)))
    }

    func testSearchesAreAlsoTriedTheWayTheDirectorySpellsThem() {
        XCTAssertEqual(OpenMeteo.spellings(of: "Tokyo"), ["Tokyo"])
        XCTAssertTrue(OpenMeteo.spellings(of: "Peggy’s Cove").contains("Peggys Cove"))
        XCTAssertTrue(OpenMeteo.spellings(of: "Paris Texas").contains("Paris, Texas"))
        XCTAssertEqual(OpenMeteo.spellings(of: "Portland ME").first, "Portland, ME")
        XCTAssertEqual(OpenMeteo.spellings(of: "London, UK").last, "London")
    }

    func testOnlyHiccupsAreTriedAgain() {
        XCTAssertTrue(OpenMeteo.isHiccup(URLError(.networkConnectionLost)))
        XCTAssertTrue(OpenMeteo.isHiccup(OpenMeteo.Failure.status(503)))
        for e: Error in [URLError(.notConnectedToInternet), URLError(.timedOut), URLError(.cancelled), OpenMeteo.Failure.status(429), CancellationError()] {
            XCTAssertFalse(OpenMeteo.isHiccup(e), "\(e)")
        }
    }

    func testSceneryForAPlace() {
        func scenery(_ height: Double?, _ people: Double = 5000) -> Scenery {
            OpenMeteo.Match(id: 1, name: "x", latitude: 0, longitude: 0, elevation: height, population: people, country_code: "NL").scenery
        }
        for height: Double? in [nil, -9999, -1, 0, 12] { XCTAssertEqual(scenery(height), .coast) } // the directory lists Monaco at -9999 m
        XCTAssertEqual(scenery(-70), .desert)
        XCTAssertEqual(scenery(1600), .alpine)
        XCTAssertEqual(scenery(100, 30_000), .city)
    }

    func testClock() {
        XCTAssertEqual(Clock.time(0), "12:00 AM")
        XCTAssertEqual(Clock.time(15.5), "3:30 PM")
        XCTAssertEqual(Clock.time(23.999), "12:00 AM")
        XCTAssertEqual(Clock.hour(24), "midnight")
        XCTAssertEqual(Clock.weekday("2026-12-24", .wide), "Thursday")
    }

    func testSun() {
        let tokyo = Place.defaults[0]
        XCTAssertEqual(SceneState.sun(tokyo, offset: 9, date: "2026-06-21", hour: 11.7).alt, 77.7, accuracy: 1)
        XCTAssertLessThan(SceneState.sun(tokyo, offset: 9, date: "2026-06-21", hour: 0).alt, -25)
    }

    func testLiveResponseWithGaps() throws {
        let json = """
            {"utc_offset_seconds":3600,"hourly":{"time":["2026-01-01T00:00"],"temperature_2m":[3],"apparent_temperature":[null],"precipitation_probability":[null],
            "precipitation":[0],"snowfall":[0],"snow_depth":[0.12],"weather_code":[3],"cloud_cover":[80],"wind_speed_10m":[9]},
            "daily":{"time":["2026-01-01"],"weather_code":[3],"temperature_2m_max":[5],"temperature_2m_min":[1],"precipitation_sum":[0],"snowfall_sum":[0]}}
            """
        let f = try JSONDecoder().decode(OpenMeteo.Response.self, from: Data(json.utf8)).forecast()
        XCTAssertEqual(f.offset, 1)
        XCTAssertEqual(f.hours[0].feels, 3)
        XCTAssertEqual(f.hours[0].depth, 12, accuracy: 0.001)
    }

    func testPlacePicturesAreDrawnOnClearBackground() async throws {
        for place in Place.defaults {
            let began = Date.now
            let drawn = await Snapshots.shared.picture(place.scenery, SceneState(), size: CGSize(width: 186, height: 168))
            let image = try XCTUnwrap(drawn, "\(place.name) is missing")
            print("PICTURE", place.name, image.size, image.scale, Date.now.timeIntervalSince(began))
            let cg = try XCTUnwrap(image.cgImage)
            var pixels = [UInt8](repeating: 0, count: 100 * 100 * 4)
            let ctx = try XCTUnwrap(CGContext(data: &pixels, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 100, height: 100))
            let solid = stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] > 200 }.count
            XCTAssertGreaterThan(solid, 1500, "\(place.name) is missing")
            XCTAssertLessThan(solid, 9000, "\(place.name) has an opaque background")
        }
    }

    /// Clouds, beams and roofs must end inside the picture, not at its edge.
    func testPlacePicturesHaveCleanEdges() async throws {
        var overcast = SceneState()
        overcast.cloud = 1
        overcast.alt = -20
        for place in Place.defaults {
            let drawn = await Snapshots.shared.picture(place.scenery, overcast, size: CGSize(width: 372, height: 336))
            let cg = try XCTUnwrap(drawn?.cgImage, place.name)
            let w = 372, h = 336
            var pixels = [UInt8](repeating: 0, count: w * h * 4)
            let ctx = try XCTUnwrap(CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            func painted(_ x: Int, _ y: Int) -> Bool { pixels[(y * w + x) * 4 + 3] > 40 }
            let rows = (0..<w).filter { painted($0, 1) || painted($0, h - 2) }.count
            let columns = (0..<h).filter { painted(1, $0) || painted(w - 2, $0) }.count
            XCTAssertEqual(rows, 0, "\(place.name) is cut off at the top or bottom")
            XCTAssertEqual(columns, 0, "\(place.name) is cut off at a side")
        }
    }

    func testEverySceneLoadsAndDressesForTheWeek() {
        for place in Place.defaults {
            let world = Diorama(place.scenery), f = Forecast.sample(for: place)
            XCTAssertEqual(f.hours.count, 168)
            for day in 0..<7 { world.update(SceneState(place, f, summaryOf: day), time: 1, yaw: 0) }
            var meshes = 0
            world.scene.rootNode.enumerateHierarchy { n, _ in if n.geometry != nil { meshes += 1 } }
            XCTAssertGreaterThan(meshes, 5)
        }
    }

    // MARK: Screens

    /// Puts the whole app in a window of any size.
    @MainActor private func window(_ size: CGSize, _ store: WeatherStore, tab: String = "today", moving: Bool) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        UserDefaults.standard.set(tab, forKey: "demoTab")
        defer { UserDefaults.standard.removeObject(forKey: "demoTab") }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = UIHostingController(rootView: RootView().environment(store).environment(\.scenePhase, moving ? .active : .inactive))
        window.makeKeyAndVisible()
        return window
    }

    /// 320 points is an iPhone SE or mini with larger text turned on in Display Zoom. The pictures are for checking by eye.
    @MainActor func testNarrowestScreen() async throws {
        let defaults = UserDefaults(suiteName: "tests")!
        struct Saved: Encodable { var places: [Place]; var current: String; var fahrenheit: Bool }
        for (name, scenery, celsius) in [("Longyearbyen", Scenery.alpine, -89.2), ("San Cristóbal de las Casas", .coast, 56.7), ("Tokyo", .city, 9)] {
            defaults.removePersistentDomain(forName: "tests")
            let place = Place(id: "x", name: name, region: "", lat: 40, lon: 0, scenery: scenery)
            var f = Forecast.sample(for: place)
            f.isSample = false
            for i in f.hours.indices { f.hours[i].temp = celsius; f.hours[i].feels = celsius - 9; f.hours[i].wind = 140 }
            for i in f.days.indices { f.days[i].max = celsius + 1; f.days[i].min = celsius - 9 }
            defaults.set(try JSONEncoder().encode(Saved(places: [place], current: "x", fahrenheit: true)), forKey: "saved")
            defaults.set(try JSONEncoder().encode(["x": f]), forKey: "forecasts")
            for tab in ["today", "week", "places"] {
                let w = try window(CGSize(width: 320, height: 568), WeatherStore(defaults: defaults), tab: tab, moving: false)
                try await Task.sleep(for: .seconds(2))
                let image = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
                let a = XCTAttachment(image: image)
                a.name = "narrow-\(scenery.rawValue)-\(tab)"
                a.lifetime = .keepAlways
                add(a)
                w.isHidden = true
            }
        }
    }

    /// Goes round the places again and again. A world that was shown before must not stay behind in memory.
    @MainActor func testWorldsDoNotPileUpInMemory() async throws {
        func megabytes() -> Double {
            var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            let ok = withUnsafeMutablePointer(to: &info) { p in
                p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
            }
            return ok == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
        }
        let s = store()
        await s.refresh()
        let w = try window(CGSize(width: 390, height: 844), s, moving: true)
        var marks: [Double] = []
        for _ in 0..<7 {
            for place in s.places { s.currentID = place.id; try await Task.sleep(for: .milliseconds(900)) }
            marks.append(megabytes().rounded())
        }
        print("PICTURE memory after each round, MB:", marks)
        w.isHidden = true
        // Apple's memory checks hold on to everything for a while, on purpose
        if ProcessInfo.processInfo.environment["CHECKED"] == nil { XCTAssertLessThan(marks[6] - marks[2], 60, "it keeps growing: \(marks)") }
    }

    /// Makes a mistake on purpose, to prove that the checks in the workflow notice one. Skipped anywhere else.
    func testDeliberateMistake() throws {
        switch ProcessInfo.processInfo.environment["MISTAKE"] {
        case "threads":
            final class Shared: @unchecked Sendable { var n = 0 }
            let shared = Shared()
            DispatchQueue.concurrentPerform(iterations: 8) { _ in for _ in 0..<1000 { shared.n += 1 } }
            print("counted to", shared.n)
        case "memory":
            let bytes = UnsafeMutablePointer<UInt8>.allocate(capacity: 16)
            defer { bytes.deallocate() }
            print("one too far:", bytes[Int("16")!])
        default: throw XCTSkip("only for the workflow")
        }
    }

    // MARK: Store

    /// A store with saved data of its own that never touches the network.
    @MainActor private func store() -> WeatherStore {
        let defaults = UserDefaults(suiteName: "tests")!
        defaults.removePersistentDomain(forName: "tests")
        defaults.set(true, forKey: "demoSample")
        return WeatherStore(defaults: defaults)
    }

    @MainActor func testAddingAKnownPlaceAgainOpensIt() {
        let s = store()
        s.add(Place(id: "1850147", name: "Tokyo", region: "Japan", lat: 35.6895, lon: 139.69171, scenery: .city))
        XCTAssertEqual(s.places.count, 4)
        XCTAssertEqual(s.currentID, "tokyo")
        s.add(Place(id: "1", name: "Paris", region: "France", lat: 48.85, lon: 2.35, scenery: .city))
        s.add(Place(id: "2", name: "Paris", region: "Texas", lat: 33.66, lon: -95.56, scenery: .city))
        XCTAssertEqual(s.places.count, 6)
        XCTAssertEqual(s.current.region, "Texas")
        s.add(Place(id: "6102217", name: "Peggys Cove", region: "Nova Scotia", lat: 44.49, lon: -63.92, scenery: .coast))
        XCTAssertEqual(s.currentID, "peggys-cove")
    }

    /// Reopening without a connection shows the last real forecast and its age, not an invented one.
    @MainActor func testOldForecastsAreKeptAndSaidToBeOld() throws {
        let defaults = UserDefaults(suiteName: "tests")!
        defaults.removePersistentDomain(forName: "tests")
        var kept = Forecast.sample(for: Place.defaults[0])
        kept.isSample = false
        kept.loaded = .now.addingTimeInterval(-3.5 * 3600)
        var over = Forecast.sample(for: Place.defaults[1], now: .now.addingTimeInterval(-9 * 86400))
        over.isSample = false
        defaults.set(try JSONEncoder().encode(["tokyo": kept, "zermatt": over]), forKey: "forecasts")
        let s = WeatherStore(defaults: defaults)
        XCTAssertEqual(s.forecasts["tokyo"]?.isSample, false)
        XCTAssertNil(s.forecasts["zermatt"], "a week that is over is no use")
        XCTAssertNil(s.caveat(for: s.places))
    }

    /// iOS can start the app before the phone is unlocked, when saved data can't be read yet.
    @MainActor func testPlacesAreReadAgainOnceThePhoneIsUnlocked() async throws {
        let early = store(), defaults = UserDefaults(suiteName: "tests")!
        XCTAssertEqual(early.places.count, 4)
        struct Saved: Encodable { var places: [Place]; var current: String; var fahrenheit: Bool }
        let mine = Place(id: "7", name: "Mine", region: "", lat: 10, lon: 10, scenery: .coast)
        defaults.set(try JSONEncoder().encode(Saved(places: [mine], current: "7", fahrenheit: true)), forKey: "saved")
        await early.refreshIfStale()
        XCTAssertEqual(early.places, [mine])
        XCTAssertTrue(early.fahrenheit)
    }

    @MainActor func testDamagedDataIsIgnored() {
        let defaults = UserDefaults(suiteName: "tests")!
        for junk in ["", "{", "null", "[]", #"{"places":[]}"#, #"{"places":[{"id":1}],"current":"x","fahrenheit":true}"#] {
            defaults.set(Data(junk.utf8), forKey: "saved")
            defaults.set(Data(junk.utf8), forKey: "forecasts")
            XCTAssertEqual(WeatherStore(defaults: defaults).places.count, 4, junk)
        }
    }

    @MainActor func testPlacesAndUnitsAreRemembered() {
        let s = store()
        s.fahrenheit = false
        s.currentID = "marfa"
        s.setScenery(.coast, for: s.current)
        s.remove(s.places[0])
        let again = WeatherStore(defaults: UserDefaults(suiteName: "tests")!)
        XCTAssertEqual(again.places.map(\.id), ["zermatt", "peggys-cove", "marfa"])
        XCTAssertEqual(again.current.scenery, .coast)
        XCTAssertFalse(again.fahrenheit)
        again.remove(again.current)
        XCTAssertEqual(again.currentID, "zermatt")
        again.remove(again.places[0]); again.remove(again.places[0])
        XCTAssertEqual(again.places.count, 1, "the last place stays")
    }

    @MainActor func testForecastOfARemovedPlaceIsDropped() async {
        let s = store()
        s.add(Place(id: "9", name: "Gone", region: "", lat: 1, lon: 1, scenery: .city))
        s.remove(s.current)
        await s.refresh()
        XCTAssertNil(s.forecasts["9"])
        XCTAssertEqual(s.forecasts.count, 4)
    }

    @MainActor func testDayTotals() {
        let s = store()
        s.fahrenheit = false
        func day(_ code: Int, _ precip: Double, _ snow: Double) -> Day { Day(date: "2026-12-24", code: code, max: 1, min: 0, precip: precip, snow: snow) }
        let f = Forecast(isSample: false, offset: 0, hours: [], days: [day(73, 5, 6.2), day(61, 4, 0.3), day(0, 0, 0)])
        XCTAssertEqual(s.total(f.days[0], in: f).amount, "6.2 cm")
        XCTAssertEqual(s.total(f.days[1], in: f).name, "Rain")
        XCTAssertEqual(s.total(f.days[2], in: f).name, "Snow")
        let dry = Forecast(isSample: false, offset: 0, hours: [], days: [day(0, 0, 0), Day(date: "2026-12-25", code: 0, max: -9, min: -19, precip: 0, snow: 0)])
        XCTAssertEqual(dry.days.map { s.total($0, in: dry).name }, ["Rain", "Snow"])
        XCTAssertEqual(s.rain(0.4), "0.4 mm")
        XCTAssertEqual(s.rain(0), "0 mm")
        XCTAssertEqual(s.rain(12.3), "12 mm")
        XCTAssertEqual(s.degrees(-3), "−3")
    }
}
