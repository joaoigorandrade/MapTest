//
//  ContentView.swift
//  MapTest
//
//  Created by Joao Igor de Andrade Oliveira on 26/08/26.
//

import Combine
import MapKit
import SwiftUI

struct ContentView: View {
    /// MapKit reports the visible region continuously while the user pans, and every report costs a
    /// fresh batch of pins and a full annotation rebuild. Wait for the gesture to settle first.
    private static let regionSettleDelay = DispatchQueue.SchedulerTimeType.Stride.milliseconds(250)

    /// The map's pins are sent into a channel anyone can resolve, so this view never has to hand
    /// anything to `MapScreen` — or to the controls, which drive the map on their own.
    private let map: MapChannel

    /// Built once, in `init`: `onReceive` resubscribes whenever it is handed a new publisher, which
    /// would restart the debounce on every body evaluation.
    private let settledRegions: AnyPublisher<MKCoordinateRegion, Never>

    init() {
        let map = MapChannel.resolve()
        self.map = map
        self.settledRegions = map.visibleRegion
            .dropFirst()
            .removeDuplicates()
            .debounce(for: Self.regionSettleDelay, scheduler: DispatchQueue.main)
            .eraseToAnyPublisher()
    }

    var body: some View {
        MapScreen()
            .overlay(alignment: .bottomTrailing) { MapControls() }
            .onAppear {
                map.pins.send(MapPinItem.mockPins(in: MapScreen.defaultRegion))
            }
            .onReceive(settledRegions) { region in
                map.pins.send(MapPinItem.mockPins(in: region))
            }
    }
}

#Preview {
    ContentView()
}
