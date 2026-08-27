//
//  MapChannel.swift
//  MapTest
//

import Combine
import CoreLocation
import MapKit

/// Identifies one map. Resolve the same id from anywhere and you get the same map.
struct MapChannelID: Hashable {
    let rawValue: String

    init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    nonisolated static let `default` = MapChannelID("default")
}

/// The map, as four Combine subjects — its state, and the moves you can ask of it.
///
/// There is no model and nothing to own: any view, at any depth and anywhere in the app, calls
/// `MapChannel.resolve()` and drives the map by sending into these subjects. `MapChannel` is a value
/// type, but its subjects are references, so every resolution of the same id talks to the same map.
///
/// ```swift
/// let map = MapChannel.resolve()
/// map.pins.send(pins)                                   // what's on the map
/// map.selection.send(42)                                // select a pin
/// map.camera.send(.region(center: c, span: s, animated: true))
/// let onScreen = map.pins.value.filter { map.visibleRegion.value.contains($0.coordinate) }
/// ```
struct MapChannel: @unchecked Sendable {
    /// Every pin the map shows. Send a new array to replace the whole set.
    let pins = CurrentValueSubject<[MapPinItem], Never>([])

    /// The selected pin id. Two-way: the map sends into it when the user taps, and selects when
    /// you send into it. `nil` means nothing is selected.
    let selection = CurrentValueSubject<Int?, Never>(nil)

    /// The area on screen, sent by the map as the user pans and zooms.
    let visibleRegion = CurrentValueSubject<MKCoordinateRegion, Never>(MapScreen.defaultRegion)

    /// One-shot camera moves. Nothing is stored — each value is applied once.
    let camera = PassthroughSubject<CameraTarget, Never>()

    /// The channel registered under `id`, created on first resolve.
    @MainActor
    static func resolve(_ id: MapChannelID = .default) -> MapChannel {
        MapChannelRegistry.channel(for: id)
    }
}

/// Holds the live channels so `MapChannel.resolve` can hand the same one to unrelated callers.
@MainActor
enum MapChannelRegistry {
    private static var channels: [MapChannelID: MapChannel] = [:]

    static func channel(for id: MapChannelID) -> MapChannel {
        if let existing = channels[id] { return existing }
        let channel = MapChannel()
        channels[id] = channel
        return channel
    }

    /// Drops a channel — or all of them — so previews and tests start from a clean map.
    static func reset(_ id: MapChannelID? = nil) {
        if let id {
            channels[id] = nil
        } else {
            channels.removeAll()
        }
    }
}

extension MKCoordinateRegion {
    /// The region's north–south bounds.
    var latitudeRange: ClosedRange<CLLocationDegrees> {
        let inset = span.latitudeDelta / 2
        return (center.latitude - inset)...(center.latitude + inset)
    }

    /// The region's east–west bounds.
    var longitudeRange: ClosedRange<CLLocationDegrees> {
        let inset = span.longitudeDelta / 2
        return (center.longitude - inset)...(center.longitude + inset)
    }

    /// Whether `coordinate` falls inside this region's bounds.
    func contains(_ coordinate: CLLocationCoordinate2D) -> Bool {
        latitudeRange.contains(coordinate.latitude) && longitudeRange.contains(coordinate.longitude)
    }
}
