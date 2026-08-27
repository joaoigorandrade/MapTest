//
//  CameraTarget.swift
//  MapTest
//

import CoreLocation
import MapKit

/// A one-shot camera move handed to the map view.
///
/// Camera moves are events, not state: they travel through `MapChannel.camera` and are
/// applied once, so nothing has to be stored, diffed or acked afterwards.
enum CameraTarget: Equatable {
    /// Centers the map on `center` at the given zoom level.
    case region(center: CLLocationCoordinate2D, span: MKCoordinateSpan, animated: Bool)
    /// Zooms out just enough to show every one of `pins`.
    case fit(pins: [MapPinItem], animated: Bool)

    nonisolated static let defaultSpan = MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
}

extension CLLocationCoordinate2D: @retroactive Equatable {
    public static func == (lhs: CLLocationCoordinate2D, rhs: CLLocationCoordinate2D) -> Bool {
        lhs.latitude == rhs.latitude && lhs.longitude == rhs.longitude
    }
}

extension MKCoordinateSpan: @retroactive Equatable {
    public static func == (lhs: MKCoordinateSpan, rhs: MKCoordinateSpan) -> Bool {
        lhs.latitudeDelta == rhs.latitudeDelta && lhs.longitudeDelta == rhs.longitudeDelta
    }
}

extension MKCoordinateRegion: @retroactive Equatable {
    public static func == (lhs: MKCoordinateRegion, rhs: MKCoordinateRegion) -> Bool {
        lhs.center == rhs.center && lhs.span == rhs.span
    }
}
