import SceneKit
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
}
