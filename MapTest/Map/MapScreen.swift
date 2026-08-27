//
//  MapScreen.swift
//  MapTest
//

import CoreLocation
import MapKit
import SwiftUI

struct MapScreen: View {
    nonisolated static let defaultRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: -8.0476, longitude: -34.8770),
        span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
    )

    /// Which map this is. Anything that resolves the same id drives this screen — see `MapChannel`.
    var channelID: MapChannelID = .default
    var initialRegion: MKCoordinateRegion = MapScreen.defaultRegion

    var body: some View {
        MapViewRepresentable(channel: .resolve(channelID), initialRegion: initialRegion)
            .ignoresSafeArea()
    }
}

#Preview {
    MapScreen()
}
