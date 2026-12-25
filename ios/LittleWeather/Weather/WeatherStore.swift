import Observation
import SwiftUI

/// The places a person follows, their forecasts and their settings.
@MainActor @Observable
final class WeatherStore {
    private(set) var places: [Place]
    private(set) var forecasts: [String: Forecast] = [:]
    var currentID: String { didSet { save() } }
    var fahrenheit: Bool { didSet { save() } }

    /// Places whose last download didn't work.
    private var failed: Set<String> = []
    @ObservationIgnored private var loadedAt = Date.distantPast
    @ObservationIgnored private var retriedAt = Date.distantPast
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let sampleOnly: Bool

    private struct Saved: Codable { var places: [Place]; var current: String; var fahrenheit: Bool }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        places = Place.defaults
        currentID = Place.defaults[0].id
        fahrenheit = Locale.current.measurementSystem == .us
        sampleOnly = defaults.bool(forKey: "demoSample")
        restore()
    }

    var current: Place { places.first { $0.id == currentID } ?? places[0] }

    /// What to know about the numbers on screen when they are made up, or old because updating them keeps failing.
    func caveat(for places: [Place], now: Date = .now) -> String? {
        let shown = places.compactMap { forecasts[$0.id] }
        if shown.contains(where: \.isSample) { return "Sample forecast" }
        let stuck = places.filter { failed.contains($0.id) }.compactMap { forecasts[$0.id]?.loaded }
        guard let oldest = stuck.min() else { return nil }
        let hours = Int(now.timeIntervalSince(oldest) / 3600)
        if hours < 1 { return nil }
        return hours == 1 ? "Updated an hour ago" : hours < 48 ? "Updated \(hours) hours ago" : "Updated \(hours / 24) days ago"
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(Saved(places: places, current: currentID, fahrenheit: fahrenheit)), forKey: "saved")
    }

    /// Reads what an earlier run left. iOS can start an app before the phone is first unlocked, when nothing can be
    /// read yet, so this is done again once the app is on screen.
    private func restore() {
        func read<T: Decodable>(_ key: String) -> T? { defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
        if let saved: Saved = read("saved"), !saved.places.isEmpty {
            places = saved.places
            fahrenheit = saved.fahrenheit
            currentID = saved.current
        }
        if !sampleOnly, let old: [String: Forecast] = read("forecasts") { forecasts = old.compactMapValues { $0.fromToday() } }
    }

    // MARK: Places

    func add(_ new: Place) {
        // the starting places have ids of their own, so a search can find one of them again
        let place = places.first { $0.isSameTown(as: new) } ?? new
        if let i = places.firstIndex(where: { $0.id == place.id }) {
            if place.id == "here" {
                let old = places[i]
                places[i] = place
                if old.isNear(place) { places[i].scenery = old.scenery } // it may have been picked by hand
                forecasts[place.id] = nil
            }
        } else {
            places.append(place)
        }
        currentID = place.id
        Task { await load([place]) }
    }

    func remove(_ place: Place) {
        guard places.count > 1 else { return }
        places.removeAll { $0.id == place.id }
        forecasts[place.id] = nil
        failed.remove(place.id)
        if currentID == place.id { currentID = places[0].id } else { save() }
    }

    func setScenery(_ scenery: Scenery, for place: Place) {
        guard let i = places.firstIndex(where: { $0.id == place.id }) else { return }
        places[i].scenery = scenery
        save()
    }

    // MARK: Loading

    /// Called when the app opens and every minute after that.
    func refreshIfStale() async {
        if loadedAt == .distantPast, forecasts.isEmpty { restore() }
        // at midnight the week moves on, even without a new forecast
        for (id, f) in forecasts where f.daysOver() > 0 { forecasts[id] = f.fromToday() }
        if Date.now.timeIntervalSince(loadedAt) > 30 * 60 {
            await refresh()
        } else if !failed.isEmpty, Date.now.timeIntervalSince(retriedAt) > 2 * 60 {
            retriedAt = .now
            await load(places.filter { failed.contains($0.id) })
        }
    }

    func refresh() async {
        loadedAt = .now
        retriedAt = .now
        await load(places)
    }

    private func load(_ places: [Place]) async {
        // separate tasks, so that leaving a screen or the app halfway doesn't cancel the downloads
        let loads = places.map { place in Task { await load(place) } }
        for l in loads { await l.value }
        // for the next time the app opens without a connection
        if !sampleOnly { defaults.set(try? JSONEncoder().encode(forecasts.filter { !$0.value.isSample }), forKey: "forecasts") }
    }

    private func load(_ place: Place) async {
        let live = sampleOnly ? nil : try? await OpenMeteo.forecast(for: place)
        // it may have been removed, or "here" may have moved, while this was on its way
        guard let current = places.first(where: { $0.id == place.id }), current.lat == place.lat, current.lon == place.lon else { return }
        if live != nil || sampleOnly { failed.remove(place.id) } else { failed.insert(place.id) }
        if let live {
            forecasts[place.id] = live
        } else if forecasts[place.id] == nil {
            // never swap a real forecast for a sample one
            forecasts[place.id] = .sample(for: place)
        }
    }

    // MARK: Units

    func degrees(_ celsius: Double) -> String {
        let v = Int((fahrenheit ? celsius * 1.8 + 32 : celsius).rounded())
        return v < 0 ? "−\(-v)" : "\(v)"
    }
    func speed(_ kmh: Double) -> String { fahrenheit ? "\(Int((kmh * 0.621).rounded())) mph" : "\(Int(kmh.rounded())) km/h" }
    func rain(_ mm: Double) -> String { fahrenheit ? String(format: "%.1f in", mm / 25.4) : Self.metric(mm, "mm") }
    func snow(_ cm: Double) -> String { fahrenheit ? String(format: "%.1f in", cm / 2.54) : Self.metric(cm, "cm") }
    /// Small amounts keep a decimal, so that drizzle doesn't read as nothing.
    private static func metric(_ v: Double, _ unit: String) -> String { v > 0 && v < 9.95 ? String(format: "%.1f \(unit)", v) : "\(Int(v.rounded())) \(unit)" }

    /// What fell on a day, in line with how the day is described. A dry day counts as no snow in a snowy week or in frost.
    func total(_ day: Day, in f: Forecast) -> (name: String, amount: String) {
        let snowy = Sky.isSnow(day.code) || (!Sky.isRain(day.code) && (day.snow >= 0.1 || (day.precip < 0.1 && (day.max < 1 || f.days.contains { $0.snow >= 0.5 }))))
        return snowy ? ("Snow", snow(day.snow)) : ("Rain", rain(day.precip))
    }
}
