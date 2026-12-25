import Foundation

enum Scenery: String, Codable, CaseIterable, Identifiable, Sendable {
    case city, alpine, coast, desert
    var id: String { rawValue }
    var title: String {
        switch self {
        case .city: "City"
        case .alpine: "Mountains"
        case .coast: "Coast"
        case .desert: "Desert"
        }
    }
    var symbol: String {
        switch self {
        case .city: "building.2"
        case .alpine: "mountain.2"
        case .coast: "water.waves"
        case .desert: "sun.dust"
        }
    }
}

struct Place: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var region: String
    var lat: Double
    var lon: Double
    var scenery: Scenery

    func isSameTown(as o: Place) -> Bool { id != "here" && o.id != "here" && plainName == o.plainName && isNear(o) }
    func isNear(_ o: Place) -> Bool { abs(lat - o.lat) < 0.2 && abs(lon - o.lon) < 0.2 }
    /// Only the letters, since the place directory writes "Peggys Cove".
    private var plainName: String { name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).filter(\.isLetter) }

    static let defaults = [
        Place(id: "tokyo", name: "Tokyo", region: "Japan", lat: 35.68, lon: 139.69, scenery: .city),
        Place(id: "zermatt", name: "Zermatt", region: "Switzerland", lat: 46.02, lon: 7.75, scenery: .alpine),
        Place(id: "peggys-cove", name: "Peggy’s Cove", region: "Nova Scotia", lat: 44.49, lon: -63.92, scenery: .coast),
        Place(id: "marfa", name: "Marfa", region: "Texas", lat: 30.31, lon: -104.02, scenery: .desert),
    ]
}

struct Hour: Codable, Sendable {
    /// Local clock hour, 0 to 23.
    var clock: Int
    var temp, feels, prob, precip, snow, depth: Double
    var code: Int
    var cloud, wind: Double
}

struct Day: Codable, Sendable {
    /// "yyyy-MM-dd" at the place itself.
    var date: String
    var code: Int
    var max, min, precip, snow: Double
}

struct Forecast: Codable, Sendable {
    var isSample: Bool
    /// Hours ahead of UTC.
    var offset: Double
    var hours: [Hour]
    var days: [Day]
    /// When it was downloaded.
    var loaded = Date.now

    /// How many of its days are over.
    func daysOver(_ now: Date = .now) -> Int {
        let today = Clock.dayString(now.addingTimeInterval(offset * 3600))
        return days.prefix { $0.date < today }.count
    }

    /// The part that isn't over, so that the first day is always today. Nil once nothing is left.
    func fromToday(_ now: Date = .now) -> Forecast? {
        let over = daysOver(now)
        guard over < days.count, over * 24 < hours.count else { return nil }
        var f = self
        f.days.removeFirst(over)
        f.hours.removeFirst(over * 24)
        return f
    }

    /// The day index and fractional hour it is at the place right now.
    func localNow(_ now: Date = .now) -> (day: Int, hour: Double) {
        let local = now.addingTimeInterval(offset * 3600)
        let parts = Clock.utc.dateComponents([.hour, .minute], from: local)
        let day = days.firstIndex { $0.date == Clock.dayString(local) } ?? 0
        return (day, Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
    }

    /// Conditions at a fractional hour, blended between the hours either side.
    func conditions(day: Int, hour: Double) -> (index: Int, value: Hour) {
        let f = clamp(Double(day * 24) + hour, 0, Double(hours.count - 1))
        let i = Int(f), a = hours[i], b = hours[min(i + 1, hours.count - 1)], t = f - Double(i)
        var c = a
        for key in [\Hour.temp, \.feels, \.prob, \.precip, \.snow, \.depth, \.cloud, \.wind] {
            c[keyPath: key] = lerp(a[keyPath: key], b[keyPath: key], t)
        }
        return (i, c)
    }
}

enum Clock {
    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .gmt
        return c
    }()

    static func dayString(_ date: Date) -> String {
        let p = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }

    static func date(_ day: String) -> Date {
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return .now }
        return utc.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) ?? .now
    }

    static func weekday(_ day: String, _ width: Date.FormatStyle.Symbol.Weekday) -> String {
        var style = Date.FormatStyle(locale: Locale(identifier: "en"), calendar: utc)
        style.timeZone = .gmt
        return date(day).formatted(style.weekday(width))
    }

    static func hour(_ h: Int) -> String {
        let x = ((h % 24) + 24) % 24
        if x % 12 == 0 { return x == 0 ? "midnight" : "noon" }
        return "\(x % 12) \(x < 12 ? "AM" : "PM")"
    }

    static func time(_ h: Double) -> String {
        let m = Int((h * 60).rounded()) % 1440
        return String(format: "%d:%02d %@", (m / 60) % 12 == 0 ? 12 : (m / 60) % 12, m % 60, m < 720 ? "AM" : "PM")
    }
}

func clamp(_ v: Double, _ a: Double = 0, _ b: Double = 1) -> Double { Swift.min(b, Swift.max(a, v)) }
func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
func smoothstep(_ v: Double, _ a: Double, _ b: Double) -> Double {
    let t = clamp((v - a) / (b - a))
    return t * t * (3 - 2 * t)
}
