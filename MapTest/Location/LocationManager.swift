//
//  LocationManager.swift
//  MapTest
//

import Combine
import CoreLocation

final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    @Published private(set) var userLocation: CLLocationCoordinate2D?

    override init() {
        super.init()
        manager.delegate = self
        // Centering the map needs a rough fix, not a navigation-grade one. Coarser accuracy and a
        // distance filter keep the GPS quiet and stop every small drift from republishing.
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 50
    }

    /// Asks for permission if it hasn't been decided yet, and starts updates once it is granted.
    func requestAuthorization() {
        guard manager.authorizationStatus != .notDetermined else {
            manager.requestWhenInUseAuthorization()
            return
        }
        startUpdatingIfAuthorized()
    }

    private func startUpdatingIfAuthorized() {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        default:
            manager.stopUpdatingLocation()
            userLocation = nil
        }
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        startUpdatingIfAuthorized()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        userLocation = coordinate
    }
}
