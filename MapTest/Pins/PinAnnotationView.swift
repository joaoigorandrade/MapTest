//
//  PinAnnotationView.swift
//  MapTest
//

import MapKit
import SwiftUI

final class PinAnnotationView: MKAnnotationView {
    static let reuseIdentifier = "PinAnnotationView"

    /// Identifies one rendered marker. Everything that changes the artwork is in here, so any two
    /// pins with equal keys can share a single `UIImage`.
    private struct CacheKey: Equatable {
        let image: PinImage
        let isSelected: Bool
        let scale: CGFloat

        /// Exact key for `NSCache`, which needs a reference type. Spelled out rather than hashed so
        /// two different markers can never collide onto the same cached image.
        var cacheID: NSString {
            let source = switch image {
            case .asset(let name): "asset:\(name)"
            case .symbol(let name): "symbol:\(name)"
            }
            return "\(source)|\(isSelected)|\(scale)" as NSString
        }
    }

    /// Rasterizing a `PinMarker` costs a full SwiftUI render pass, and a screenful of pins is drawn
    /// from a handful of distinct markers — so cache by key. `NSCache` keeps this from growing
    /// without bound and lets the system reclaim it under memory pressure.
    private static let imageCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 256
        return cache
    }()

    /// What `image` currently holds, so view reuse and repeated selection callbacks are no-ops.
    private var renderedKey: CacheKey?

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var annotation: MKAnnotation? {
        didSet {
            guard let pin = (annotation as? MapPinAnnotation)?.pin else { return }
            configure(with: pin.image, isSelected: isSelected)
        }
    }

    override func setSelected(_ selected: Bool, animated: Bool) {
        super.setSelected(selected, animated: animated)
        guard let pin = (annotation as? MapPinAnnotation)?.pin else { return }
        configure(with: pin.image, isSelected: selected)
    }

    private func configure(with pinImage: PinImage, isSelected: Bool) {
        let key = CacheKey(image: pinImage, isSelected: isSelected, scale: displayScale)
        guard key != renderedKey else { return }

        if let cached = Self.imageCache.object(forKey: key.cacheID) {
            apply(cached, for: key)
            return
        }

        let renderer = ImageRenderer(content: PinMarker(image: pinImage, isSelected: isSelected))
        renderer.scale = key.scale
        guard let rendered = renderer.uiImage else { return }

        Self.imageCache.setObject(rendered, forKey: key.cacheID)
        apply(rendered, for: key)
    }

    private func apply(_ pinImage: UIImage, for key: CacheKey) {
        image = pinImage
        centerOffset = CGPoint(x: 0, y: -pinImage.size.height / 2)
        renderedKey = key
    }

    /// The trait is the right source, but it reads as zero before the view reaches a window — which
    /// is exactly when annotations are first configured.
    private var displayScale: CGFloat {
        traitCollection.displayScale > 0 ? traitCollection.displayScale : UIScreen.main.scale
    }
}
