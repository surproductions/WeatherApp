import Foundation

extension Forecast {
    /// A made-up week, shown (and labelled as a sample) only when no real forecast is available.
    static func sample(for place: Place, now: Date = .now) -> Forecast {
        struct Recipe { var base, swing: Double; var codes: [Int]; var wet: [Double]; var wind: Double; var from: Int; var snowy = false; var drift: [Double]? }
        let s: Recipe = switch place.scenery {
        case .city: Recipe(base: 17, swing: 4, codes: [61, 2, 0, 61, 3, 1, 0], wet: [9, 0, 0, 14, 0, 0, 0], wind: 11, from: 19)
        case .alpine: Recipe(base: -1, swing: 4, codes: [0, 73, 75, 2, 0, 71, 1], wet: [0, 6, 14, 0, 0, 4, 0], wind: 9, from: 8, snowy: true, drift: [2, 0, -3, -5, -6, -2, 3])
        case .coast: Recipe(base: 8, swing: 3, codes: [2, 61, 3, 45, 0, 95, 2], wet: [0, 11, 0, 0, 0, 18, 0], wind: 48, from: 13)
        case .desert: Recipe(base: 22, swing: 9, codes: [0, 0, 1, 0, 0, 2, 0], wet: [0, 0, 0, 0, 0, 0, 0], wind: 16, from: 0)
        }
        let offset = (place.lon / 15).rounded()
        var hours: [Hour] = [], days: [Day] = [], depth = 0.0
        for d in 0..<7 {
            let drift = s.drift?[d] ?? sin(Double(d) * 1.7) * 1.8
            var slice: [Hour] = []
            for h in 0..<24 {
                let raining = s.wet[d] > 0 && h >= s.from && h < s.from + 8
                let amount = raining ? max(0, sin((Double(h - s.from) + 0.5) / 8 * .pi)) * s.wet[d] / 5 : 0
                let falls = amount > 0.05, wetDay = s.codes[d] >= 50
                let code = falls || !wetDay ? s.codes[d] : 2
                let snow = s.snowy ? amount : 0
                depth = max(0, depth + snow - (s.snowy ? 0.04 : 1))
                let temp = s.base + drift + s.swing * cos(Double(h - 15) / 12 * .pi)
                let cloud = falls ? 0.95 : [0: 0.05, 1: 0.2, 2: 0.45, 3: 0.95, 45: 0.8][code] ?? 0.5
                slice.append(Hour(clock: h, temp: temp, feels: temp - s.wind / 15, prob: falls ? 85 : wetDay ? 25 : 5, precip: amount, snow: snow,
                                  depth: depth, code: code, cloud: cloud, wind: s.wind * (0.8 + 0.3 * sin(Double(h) / 3 + Double(d)))))
            }
            hours += slice
            let temps = slice.map(\.temp)
            days.append(Day(date: Clock.dayString(now.addingTimeInterval(offset * 3600 + Double(d) * 86400)), code: s.codes[d],
                            max: temps.max() ?? 0, min: temps.min() ?? 0, precip: slice.reduce(0) { $0 + $1.precip }, snow: slice.reduce(0) { $0 + $1.snow }))
        }
        return Forecast(isSample: true, offset: offset, hours: hours, days: days)
    }
}
