import Observation
import SwiftUI

/// The places a person follows, their forecasts and their settings.
@MainActor @Observable
final class WeatherStore {
    private(set) var places: [Place]
    private(set) var forecasts: [String: Forecast] = [:]
    var currentID: String { didSet { save() } }
    var fahrenheit: Bool { didSet { save() } }

    @ObservationIgnored private var loadedAt = Date.distantPast
    @ObservationIgnored private var retriedAt = Date.distantPast
    /// Places whose last download didn't work.
    @ObservationIgnored private var failed: Set<String> = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let sampleOnly: Bool

    private struct Saved: Codable { var places: [Place]; var current: String; var fahrenheit: Bool }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: "saved").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        places = saved.flatMap { $0.places.isEmpty ? nil : $0.places } ?? Place.defaults
        currentID = saved?.current ?? Place.defaults[0].id
        fahrenheit = saved?.fahrenheit ?? (Locale.current.measurementSystem == .us)
        sampleOnly = defaults.bool(forKey: "demoSample")
        if let place = defaults.string(forKey: "demoPlace") { currentID = place }
    }

    var current: Place { places.first { $0.id == currentID } ?? places[0] }
    var showsSample: Bool { places.contains { forecasts[$0.id]?.isSample == true } }

    private func save() {
        defaults.set(try? JSONEncoder().encode(Saved(places: places, current: currentID, fahrenheit: fahrenheit)), forKey: "saved")
    }

    // MARK: Places

    func add(_ new: Place) {
        // the starting places have ids of their own, so a search can find one of them again
        let place = places.first { $0.isSameTown(as: new) } ?? new
        if let i = places.firstIndex(where: { $0.id == place.id }) {
            if place.id == "here" { places[i] = place; forecasts[place.id] = nil }
        } else {
            places.append(place)
        }
        currentID = place.id
        Task { await load(place) }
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

    func refreshIfStale() async {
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
        Trace.mark("forecast \(place.id)")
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

    /// What fell on a day. A dry day in a snowy week counts as no snow, but a wet one as rain.
    func total(_ day: Day, in f: Forecast) -> (name: String, amount: String) {
        let snowy = day.snow >= 0.1 || (day.precip < 0.1 && f.days.contains { $0.snow >= 0.5 })
        return snowy ? ("Snow", snow(day.snow)) : ("Rain", rain(day.precip))
    }
}
