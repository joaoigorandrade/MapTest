//
//  MapPinItem+Mock.swift
//  MapTest
//

import CoreLocation
import Foundation
import MapKit

extension MapPinItem {
    
    nonisolated private static let maxLevel = 19
    nonisolated static func mockPins(in region: MKCoordinateRegion, limit: Int = 120) -> [MapPinItem] {
        let deepest = Self.deepestLevel(for: region)
        var pins: [MapPinItem] = []

        for level in 0...deepest {
            for tile in Tile.tiles(at: level, covering: region) {
                for pin in tile.pins where region.contains(pin.coordinate) {
                    pins.append(pin)
                    if pins.count == limit { return pins }
                }
            }
        }

        return pins
    }

    nonisolated private static func deepestLevel(for region: MKCoordinateRegion) -> Int {
        let visibleSpan = max(region.span.longitudeDelta, 1e-6)
        let level = Int(ceil(log2(360 / visibleSpan))) + 1
        return min(max(level, 0), maxLevel)
    }
}

// MARK: - Tiles

/// One cell of the equirectangular quadtree: `2^level` columns and rows spanning the whole world.
nonisolated private struct Tile {
    let level: Int
    let column: Int
    let row: Int

    var width: CLLocationDegrees { 360 / Double(1 << level) }
    var height: CLLocationDegrees { 180 / Double(1 << level) }
    var west: CLLocationDegrees { -180 + Double(column) * width }
    var north: CLLocationDegrees { 90 - Double(row) * height }

    /// Every tile of `level` that overlaps the region's bounds.
    static func tiles(at level: Int, covering region: MKCoordinateRegion) -> [Tile] {
        let side = 1 << level
        let width = 360 / Double(side)
        let height = 180 / Double(side)
        let longitudes = region.longitudeRange
        let latitudes = region.latitudeRange

        let columns = clampedRange(
            Int(floor((longitudes.lowerBound + 180) / width))...Int(floor((longitudes.upperBound + 180) / width)),
            limit: side
        )
        let rows = clampedRange(
            Int(floor((90 - latitudes.upperBound) / height))...Int(floor((90 - latitudes.lowerBound) / height)),
            limit: side
        )

        return rows.flatMap { row in columns.map { Tile(level: level, column: $0, row: row) } }
    }

    private static func clampedRange(_ range: ClosedRange<Int>, limit: Int) -> ClosedRange<Int> {
        let lower = min(max(range.lowerBound, 0), limit - 1)
        let upper = min(max(range.upperBound, lower), limit - 1)
        return lower...upper
    }

    /// The tile's own pins. Seeded by its coordinates, so this is stable for the life of the app.
    var pins: [MapPinItem] {
        var rng = SplitMix64(seed: MockNoise.hash(UInt64(level), UInt64(column), UInt64(row), 0x9151))
        let catalog = PlaceCatalog.catalog(forLevel: level)

        return (0..<placeCount(using: &rng)).map { index in
            let (latitude, longitude) = position(index: index, using: &rng)
            return MapPinItem(
                id: Int(truncatingIfNeeded: MockNoise.hash(UInt64(level), UInt64(column), UInt64(row), UInt64(index)) >> 1),
                image: .symbol(catalog.pick(using: &rng)),
                latitude: latitude,
                longitude: longitude
            )
        }
    }

    /// How many places this tile holds — driven by the density field at its centre, so cities carry
    /// several per tile and empty country carries none.
    private func placeCount(using rng: inout SplitMix64) -> Int {
        let density = MockNoise.density(latitude: north - height / 2, longitude: west + width / 2)
        let expected = 7.5 * pow(density, 2.2)
        let whole = Int(expected)
        return whole + (Double.random(in: 0..<1, using: &rng) < expected - Double(whole) ? 1 : 0)
    }

    /// A spot inside the tile. Close in, places line up along one axis or the other, the way shop
    /// fronts follow a street instead of dusting a block evenly.
    private func position(index: Int, using rng: inout SplitMix64) -> (CLLocationDegrees, CLLocationDegrees) {
        var acrossTile = Double.random(in: 0..<1, using: &rng)
        var downTile = Double.random(in: 0..<1, using: &rng)

        if level >= 14 {
            let streets = 8.0
            let jitter = Double.random(in: -0.1...0.1, using: &rng) / streets
            if Bool.random(using: &rng) {
                downTile = (floor(downTile * streets) + 0.5) / streets + jitter
            } else {
                acrossTile = (floor(acrossTile * streets) + 0.5) / streets + jitter
            }
        }

        return (north - downTile * height, west + acrossTile * width)
    }
}

// MARK: - Density field

nonisolated private enum MockNoise {
    /// How built-up a coordinate is, in `0...1`. Two octaves: broad regions that read as populated,
    /// and a finer grain inside them that separates busy streets from quiet ones.
    static func density(latitude: CLLocationDegrees, longitude: CLLocationDegrees) -> Double {
        let region = noise(latitude: latitude, longitude: longitude, cellSize: 1.5, salt: 0x5EED)
        let neighbourhood = noise(latitude: latitude, longitude: longitude, cellSize: 0.12, salt: 0xBEEF)
        return min(max(0.65 * region + 0.35 * neighbourhood, 0), 1)
    }

    /// Value noise: hashed lattice corners, smoothly interpolated.
    private static func noise(
        latitude: CLLocationDegrees,
        longitude: CLLocationDegrees,
        cellSize: Double,
        salt: UInt64
    ) -> Double {
        let x = longitude / cellSize
        let y = latitude / cellSize
        let x0 = floor(x)
        let y0 = floor(y)
        let fadeX = smoothstep(x - x0)
        let fadeY = smoothstep(y - y0)

        let top = mix(corner(x0, y0, salt), corner(x0 + 1, y0, salt), fadeX)
        let bottom = mix(corner(x0, y0 + 1, salt), corner(x0 + 1, y0 + 1, salt), fadeX)
        return mix(top, bottom, fadeY)
    }

    private static func corner(_ x: Double, _ y: Double, _ salt: UInt64) -> Double {
        let bits = hash(UInt64(bitPattern: Int64(x)), UInt64(bitPattern: Int64(y)), salt, 0)
        return Double(bits >> 11) / Double(1 << 53)
    }

    private static func smoothstep(_ t: Double) -> Double { t * t * (3 - 2 * t) }
    private static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    static func hash(_ a: UInt64, _ b: UInt64, _ c: UInt64, _ d: UInt64) -> UInt64 {
        var state = 0xCBF29CE484222325 as UInt64
        for value in [a, b, c, d] {
            state = (state ^ value) &* 0x100000001B3
            state ^= state >> 29
        }
        return state
    }
}

/// Reproducible generator: the same seed always replays the same tile.
nonisolated private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

// MARK: - Places

/// A weighted mix of place types, so a batch of pins looks like a high street — mostly food and
/// shops, the occasional hospital — rather than one of everything.
nonisolated private struct PlaceCatalog {
    private let entries: [(symbol: String, weight: Int)]
    private let totalWeight: Int

    private init(_ entries: [(String, Int)]) {
        self.entries = entries.map { (symbol: $0.0, weight: $0.1) }
        self.totalWeight = entries.reduce(0) { $0 + $1.1 }
    }

    func pick(using rng: inout SplitMix64) -> String {
        var roll = Int.random(in: 0..<totalWeight, using: &rng)
        for entry in entries {
            roll -= entry.weight
            if roll < 0 { return entry.symbol }
        }
        return entries[0].symbol
    }

    /// Coarse tiles carry the things you would pick out from far away; fine tiles carry the places
    /// you only notice once you are on the street.
    static func catalog(forLevel level: Int) -> PlaceCatalog { level <= 10 ? landmarks : everyday }

    private static let landmarks = PlaceCatalog([
        ("airplane", 6), ("building.columns.fill", 8), ("tree.fill", 7), ("beach.umbrella.fill", 5),
        ("cross.fill", 5), ("graduationcap.fill", 5), ("tram.fill", 6), ("ferry.fill", 3),
        ("sportscourt.fill", 4), ("mountain.2.fill", 4)
    ])

    private static let everyday = PlaceCatalog([
        ("fork.knife", 18), ("cup.and.saucer.fill", 12), ("bag.fill", 11), ("cart.fill", 8),
        ("wineglass.fill", 6), ("bed.double.fill", 5), ("tree.fill", 5), ("fuelpump.fill", 4),
        ("cross.case.fill", 4), ("tram.fill", 4), ("banknote.fill", 3), ("dumbbell.fill", 3),
        ("graduationcap.fill", 3), ("scissors", 2), ("film.fill", 2), ("building.columns.fill", 2),
        ("cross.fill", 2), ("pawprint.fill", 2)
    ])
}
