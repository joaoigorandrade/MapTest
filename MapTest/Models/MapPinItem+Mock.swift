//
//  MapPinItem+Mock.swift
//  MapTest
//

import MapKit

extension MapPinItem {
    private static let symbolPool: [String] = [
        "building.columns.fill", "beach.umbrella.fill", "fork.knife", "cup.and.saucer.fill",
        "tram.fill", "mappin.circle.fill", "star.fill", "heart.fill", "house.fill", "cart.fill",
        "bag.fill", "pencil.circle.fill", "book.fill", "music.note", "camera.fill", "video.fill",
        "phone.fill", "envelope.fill", "location.fill", "bell.fill", "calendar", "clock.fill",
        "gift.fill", "cloud.fill", "sun.max.fill", "moon.fill", "drop.fill", "flame.fill",
        "bolt.fill", "gearshape.fill", "wrench.fill", "flag.fill", "figure.walk", "bicycle",
        "car.fill", "bus.fill", "airplane", "ship.fill", "tree.fill", "leaf.fill"
    ]

    @MainActor private static var nextID = 1

    /// Generates a fresh batch of pins scattered across the given region's visible bounds.
    /// Used to simulate a backend that always returns `count` pins for whatever area is on screen.
    @MainActor
    static func mockPins(in region: MKCoordinateRegion, count: Int = 100) -> [MapPinItem] {
        let latitudes = region.latitudeRange
        let longitudes = region.longitudeRange

        // Claim the whole id block up front, so the mapping below stays free of side effects.
        let firstID = nextID
        nextID += count

        return (0..<count).map { offset in
            MapPinItem(
                id: firstID + offset,
                image: .symbol(symbolPool[offset % symbolPool.count]),
                latitude: .random(in: latitudes),
                longitude: .random(in: longitudes)
            )
        }
    }
}
