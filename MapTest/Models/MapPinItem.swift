//
//  MapPinItem.swift
//  MapTest
//

import CoreLocation

enum PinImage: Hashable, Sendable {
    case asset(String)
    case symbol(String)
}

struct MapPinItem: Identifiable, Hashable, Sendable {
    let id: Int
    let image: PinImage
    let latitude: CLLocationDegrees
    let longitude: CLLocationDegrees

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
