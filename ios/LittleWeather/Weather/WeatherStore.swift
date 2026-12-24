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
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let sampleOnly: Bool

    private struct Saved: Codable { var places: [Place]; var current: String; var fahrenheit: Bool }

    init() {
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

    func add(_ place: Place) {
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
        if currentID == place.id { currentID = places[0].id } else { save() }
    }

    func setScenery(_ scenery: Scenery, for place: Place) {
        guard let i = places.firstIndex(where: { $0.id == place.id }) else { return }
        places[i].scenery = scenery
        save()
    }

    // MARK: Loading

    func refreshIfStale() async {
        if Date.now.timeIntervalSince(loadedAt) > 30 * 60 { await refresh() }
    }

    func refresh() async {
        loadedAt = .now
        // separate tasks, so that leaving a screen or the app halfway doesn't cancel the downloads
        let loads = places.map { place in Task { await load(place) } }
        for l in loads { await l.value }
    }

    private func load(_ place: Place) async {
        if !sampleOnly, let live = try? await OpenMeteo.forecast(for: place) {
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
    func rain(_ mm: Double) -> String { fahrenheit ? String(format: "%.1f in", mm / 25.4) : "\(Int(mm.rounded())) mm" }
    func snow(_ cm: Double) -> String { fahrenheit ? String(format: "%.1f in", cm / 2.54) : "\(Int(cm.rounded())) cm" }
}
