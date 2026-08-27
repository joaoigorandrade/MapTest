//
//  MapPinAnnotation.swift
//  MapTest
//

import CoreLocation
import MapKit

final class MapPinAnnotation: NSObject, MKAnnotation {
    private(set) var pin: MapPinItem
    @objc dynamic var coordinate: CLLocationCoordinate2D

    init(pin: MapPinItem) {
        self.pin = pin
        self.coordinate = pin.coordinate
        super.init()
    }

    func update(to pin: MapPinItem) {
        self.pin = pin
        coordinate = pin.coordinate
    }
}
