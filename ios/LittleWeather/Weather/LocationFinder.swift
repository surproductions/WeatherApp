import CoreLocation

/// Asks for the person's location once.
@MainActor
final class LocationFinder: NSObject, CLLocationManagerDelegate {
    enum Failure: Error { case denied }
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<CLLocation, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func find() async throws -> Place {
        finish(.failure(CancellationError()))
        let spot = try await withCheckedThrowingContinuation { c in
            waiting = c
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .denied, .restricted: finish(.failure(Failure.denied))
            default: manager.requestLocation()
            }
        }
        let mark = try? await CLGeocoder().reverseGeocodeLocation(spot).first
        let scenery: Scenery = spot.altitude > 500 ? .alpine : mark?.ocean != nil ? .coast : .city
        return Place(id: "here", name: mark?.locality ?? "My location", region: mark?.administrativeArea ?? "",
                     lat: (spot.coordinate.latitude * 100).rounded() / 100, lon: (spot.coordinate.longitude * 100).rounded() / 100, scenery: scenery)
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        waiting?.resume(with: result)
        waiting = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard waiting != nil else { return }
            switch self.manager.authorizationStatus {
            case .notDetermined: break
            case .denied, .restricted: finish(.failure(Failure.denied))
            default: self.manager.requestLocation()
            }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let spot = locations.last else { return }
        Task { @MainActor in finish(.success(spot)) }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in finish(.failure(error)) }
    }
}
