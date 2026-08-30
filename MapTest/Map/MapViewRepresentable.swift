//
//  MapViewRepresentable.swift
//  MapTest
//

import MapKit
import SwiftUI

struct MapViewRepresentable: UIViewRepresentable {
    let channel: MapChannel
    let initialRegion: MKCoordinateRegion

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.pointOfInterestFilter = .excludingAll
        mapView.register(PinAnnotationView.self, forAnnotationViewWithReuseIdentifier: PinAnnotationView.reuseIdentifier)
        mapView.register(ClusterAnnotationView.self, forAnnotationViewWithReuseIdentifier: ClusterAnnotationView.reuseIdentifier)
        mapView.setRegion(initialRegion, animated: false)
        mapView.addGestureRecognizer(context.coordinator.makeTapGesture())
        context.coordinator.observe(channel, on: mapView)
        return mapView
    }

    /// Nothing to push: the map is driven entirely by the channel's subjects.
    func updateUIView(_ mapView: MKMapView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
}
