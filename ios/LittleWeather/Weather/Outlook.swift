import Foundation

/// WMO weather codes in plain words.
enum Sky {
    static func isSnow(_ c: Int) -> Bool { (71...77).contains(c) || c == 85 || c == 86 }
    static func isStorm(_ c: Int) -> Bool { c >= 95 }
    static func isRain(_ c: Int) -> Bool { (51...67).contains(c) || (80...82).contains(c) || isStorm(c) }
    static func isFog(_ c: Int) -> Bool { c == 45 || c == 48 }

    static func describe(_ c: Int, night: Bool = false) -> String {
        switch c {
        case 0: night ? "Clear" : "Sunny"
        case 1: night ? "Mostly clear" : "Mostly sunny"
        case 2: "Some clouds"
        case 3: "Overcast"
        case 45, 48: "Foggy"
        case 51...57: "Drizzle"
        case 75, 86: "Heavy snow"
        case 65, 82: "Heavy rain"
        case let c where isStorm(c): "Thunderstorms"
        case let c where isSnow(c): "Snow"
        default: "Rain"
        }
    }

    static func kind(_ c: Int) -> (name: String, tip: String)? {
        if isSnow(c) { return ("Snow", "Wear proper boots.") }
        if isStorm(c) { return ("Storms", "Best stay in.") }
        if isRain(c) { return ("Rain", "Take the umbrella.") }
        return nil
    }
}

extension Hour {
    /// What is falling, or else how likely that is. Showing both could read "Snow" and "2% chance of snow" at once.
    var wetness: String {
        Sky.kind(code) != nil ? Sky.describe(code) : "\(Int(prob.rounded()))% chance of \(temp < 1 ? "snow" : "rain")"
    }
}

extension Forecast {
    /// What the next 18 hours hold: a short fact, plus a bit of advice.
    func outlook(from i: Int) -> (fact: String, tip: String) {
        let ahead = Array(hours[min(i, hours.count)..<min(i + 18, hours.count)])
        guard !ahead.isEmpty else { return ("", "") }
        if let start = ahead.firstIndex(where: { Sky.kind($0.code) != nil }), let kind = Sky.kind(ahead[start].code) {
            if start > 0 { return ("\(kind.name) from \(Clock.hour(ahead[start].clock))", kind.tip) }
            guard let end = ahead.firstIndex(where: { Sky.kind($0.code) == nil }) else { return ("\(kind.name) all day", kind.tip) }
            return ("\(kind.name) until \(Clock.hour(ahead[end].clock))", kind.tip)
        }
        let wind = ahead.map(\.wind).max() ?? 0
        if wind >= 60 { return ("Gale coming", "Hold on to your hat.") }
        // the service works out the chance of rain separately, and it can be high while no hour is wet
        if let i = ahead.firstIndex(where: { $0.prob >= 50 }), let kind = Sky.kind(ahead[i].temp < 1 ? 71 : 61) {
            return ("\(kind.name) possible" + (i > 0 ? " from \(Clock.hour(ahead[i].clock))" : ""), kind.tip)
        }
        if wind >= 40 { return ("Strong wind", "Zip up your jacket.") }
        if ahead.contains(where: { Sky.isFog($0.code) }) { return ("Fog about", "Take it slow.") }
        let cloud = ahead.reduce(0) { $0 + $1.cloud } / Double(ahead.count), warmest = ahead.map(\.temp).max() ?? 0
        return (cloud < 0.25 ? "Clear skies ahead" : cloud < 0.65 ? "Clouds come and go" : "Grey but dry",
                warmest >= 28 ? "Drink plenty of water." : warmest <= 6 ? "Wrap up warm." : "No umbrella needed.")
    }
}
