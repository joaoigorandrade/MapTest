//
//  MapControls.swift
//  MapTest
//

import Combine
import CoreLocation
import MapKit
import SwiftUI

struct MapControls: View {
    var channelID: MapChannelID = .default

    @StateObject private var locationManager = LocationManager()

    private var map: MapChannel { .resolve(channelID) }

    var body: some View {
        VStack(spacing: 12) {
            randomPinButton
            centerOnUserButton
        }
        .padding(.trailing, 16)
        .padding(.bottom, 24)
        .onAppear {
            locationManager.requestAuthorization()
        }
    }

    private var randomPinButton: some View {
        Button {
            selectRandomVisiblePin()
        } label: {
            mapControlLabel("dice.fill")
        }
        .accessibilityLabel("Select a random pin")
    }

    private var centerOnUserButton: some View {
        Button {
            centerOnUser()
        } label: {
            mapControlLabel("location.fill")
        }
        .accessibilityLabel("Center on my location")
    }

    private func mapControlLabel(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.blue)
            .frame(width: 44, height: 44)
            .background(.background, in: .circle)
            .shadow(radius: 3, y: 1)
    }

    /// Picks a pin from the ones on screen — read straight off the subjects, no map involved.
    private func selectRandomVisiblePin() {
        let region = map.visibleRegion.value
        let visiblePins = map.pins.value.filter { region.contains($0.coordinate) }
        guard let pin = visiblePins.randomElement() else { return }
        map.selection.send(pin.id)
    }

    private func centerOnUser() {
        guard let coordinate = locationManager.userLocation else {
            locationManager.requestAuthorization()
            return
        }
        map.camera.send(.region(center: coordinate, span: CameraTarget.defaultSpan, animated: true))
    }
}
