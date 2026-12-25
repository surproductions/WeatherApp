import SwiftUI

/// Everything a diorama needs to know to dress itself for the weather.
struct SceneState: Equatable, Sendable {
    /// Sun altitude and hour angle, in degrees.
    var alt = 40.0, angle = 0.0
    var cloud = 0.0, rain = 0.0, snow = 0.0, cover = 0.0, wind = 0.0, fog = 0.0, storm = 0.0

    static let fields: [WritableKeyPath<SceneState, Double>] = [\.alt, \.angle, \.cloud, \.rain, \.snow, \.cover, \.wind, \.fog, \.storm]

    /// Moves towards another state. The hour angle wraps at midnight, so it jumps there.
    mutating func approach(_ goal: SceneState, _ k: Double) {
        for f in Self.fields {
            let jump = f == \SceneState.angle && abs(goal.angle - angle) > 180
            self[keyPath: f] = jump ? goal.angle : lerp(self[keyPath: f], goal[keyPath: f], k)
        }
    }

    static func sun(_ place: Place, offset: Double, date: String, hour: Double) -> (alt: Double, angle: Double) {
        let day = Double(Clock.utc.ordinality(of: .day, in: .year, for: Clock.date(date)) ?? 1), rad = Double.pi / 180
        let dec = -23.44 * cos(360 / 365 * (day + 10) * rad) * rad, lat = place.lat * rad
        var angle = (hour - offset + place.lon / 15 - 12) * 15
        angle = (angle + 180).truncatingRemainder(dividingBy: 360)
        angle = (angle < 0 ? angle + 360 : angle) - 180
        return (asin(clamp(sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(angle * rad), -1, 1)) / rad, angle)
    }

    init() {}

    init(_ place: Place, _ f: Forecast, day: Int, hour: Double) {
        let c = f.conditions(day: day, hour: hour).value
        (alt, angle) = Self.sun(place, offset: f.offset, date: f.days[day].date, hour: hour)
        // the code decides, as it does for the words; the amounts are already on their way to the next hour's
        rain = Sky.isRain(c.code) ? clamp(0.25 + sqrt(max(0, c.precip) / 5)) : 0
        snow = Sky.isSnow(c.code) ? clamp(0.3 + c.snow / 2) : 0
        // nothing falls out of a blue sky, even where the forecast says so
        cloud = rain > 0 || snow > 0 ? max(c.cloud, 0.6) : c.cloud
        cover = clamp(c.depth / 6)
        wind = clamp(c.wind / 60)
        fog = Sky.isFog(c.code) ? 1 : 0
        storm = Sky.isStorm(c.code) ? 1 : 0
    }

    /// One picture for a whole day: early afternoon light with the day's main weather.
    init(_ place: Place, _ f: Forecast, summaryOf day: Int) {
        self.init(place, f, day: day, hour: 13)
        let d = f.days[day], wet = Sky.isRain(d.code), snowy = Sky.isSnow(d.code)
        cloud = wet || snowy || d.code == 3 ? 0.9 : [0: 0.05, 1: 0.2, 2: 0.45][d.code] ?? cloud
        rain = wet ? clamp(0.3 + sqrt(d.precip / 20)) : 0
        snow = snowy ? clamp(0.35 + d.snow / 15) : 0
        cover = clamp(max(f.conditions(day: day, hour: 18).value.depth / 6, snowy ? d.snow / 5 : 0))
        fog = Sky.isFog(d.code) ? 1 : 0
        storm = Sky.isStorm(d.code) ? 1 : 0
    }
}

/// An sRGB colour that can be mixed and measured.
struct RGB: Equatable {
    var r, g, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { (self.r, self.g, self.b) = (r, g, b) }
    func mix(_ o: RGB, _ t: Double) -> RGB { RGB(lerp(r, o.r, t), lerp(g, o.g, t), lerp(b, o.b, t)) }
    var color: Color { Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255) }
    var linear: SIMD3<Double> {
        func l(_ v: Double) -> Double { let c = v / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return [l(r), l(g), l(b)]
    }
    /// Whether white text reads better on it than dark ink.
    var wantsWhiteText: Bool {
        let l = linear, y = 0.2126 * l.x + 0.7152 * l.y + 0.0722 * l.z
        return 1.05 / (y + 0.05) > (y + 0.05) / 0.061
    }
}

struct SkyColours: Equatable {
    var top, bottom: RGB

    private static let stops: [(alt: Double, top: RGB, bottom: RGB)] = [
        (-14, RGB(20, 25, 62), RGB(66, 47, 112)),
        (-5, RGB(62, 66, 132), RGB(214, 130, 138)),
        (2, RGB(118, 148, 212), RGB(250, 200, 158)),
        (12, RGB(138, 186, 238), RGB(243, 228, 204)),
        (35, RGB(116, 184, 242), RGB(230, 241, 246)),
    ]

    init(_ s: SceneState) {
        let i = Self.stops.firstIndex { $0.alt > s.alt } ?? Self.stops.count
        let lo = Self.stops[max(0, i - 1)], hi = Self.stops[min(Self.stops.count - 1, i)]
        let t = hi.alt == lo.alt ? 0 : (s.alt - lo.alt) / (hi.alt - lo.alt)
        let day = clamp((s.alt + 8) / 18), grey = clamp(s.cloud * 0.35 + max(s.rain, s.fog, s.snow * 0.5) * 0.45)
        top = lo.top.mix(hi.top, t).mix(RGB(28, 32, 58).mix(RGB(138, 158, 186), day), grey)
        bottom = lo.bottom.mix(hi.bottom, t).mix(RGB(54, 56, 92).mix(RGB(212, 217, 222), day), grey)
    }

    static let ink = Color(.sRGB, red: 20 / 255, green: 26 / 255, blue: 51 / 255)
    var whiteTop: Bool { top.mix(bottom, 0.12).wantsWhiteText }
    var topInk: Color { whiteTop ? .white : Self.ink }
    var bottomInk: Color { bottom.mix(top, 0.15).wantsWhiteText ? .white : Self.ink }
}
