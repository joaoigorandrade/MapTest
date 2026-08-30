//
//  ClusterAnnotationView.swift
//  MapTest
//

import MapKit
import SwiftUI

/// The view MapKit dequeues for an `MKClusterAnnotation` — the marker standing in for every pin
/// MapKit folded together at the current zoom.
final class ClusterAnnotationView: MKAnnotationView {
    static let reuseIdentifier = "ClusterAnnotationView"

    /// Clusters churn constantly while zooming, but they only ever draw a number: cache by the
    /// label actually rendered, so the hundreds of clusters a pan produces reuse a few images.
    private static let imageCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 128
        return cache
    }()

    /// What `image` currently holds, so view reuse onto an equal-sized cluster is a no-op.
    private var renderedKey: NSString?

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
        // Clusters must never be pushed aside by a pin — they are what stands in for the pins — so
        // the default `.required` priority is left alone, matching `PinAnnotationView`.
        collisionMode = .circle
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var annotation: MKAnnotation? {
        didSet {
            guard let cluster = annotation as? MKClusterAnnotation else { return }
            configure(with: cluster.memberAnnotations.count)
        }
    }

    private func configure(with count: Int) {
        let marker = ClusterMarker(count: count)
        let scale = displayScale
        let key = "\(marker.label)|\(marker.size)|\(scale)" as NSString
        guard key != renderedKey else { return }

        if let cached = Self.imageCache.object(forKey: key) {
            apply(cached, for: key)
            return
        }

        let renderer = ImageRenderer(content: marker)
        renderer.scale = scale
        guard let rendered = renderer.uiImage else { return }

        Self.imageCache.setObject(rendered, forKey: key)
        apply(rendered, for: key)
    }

    private func apply(_ clusterImage: UIImage, for key: NSString) {
        image = clusterImage
        // Same anchor as `PinAnnotationView`, so a cluster sits exactly where its pins will land
        // when it breaks apart.
        centerOffset = CGPoint(x: 0, y: -clusterImage.size.height / 2)
        renderedKey = key
    }

    /// The trait is the right source, but it reads as zero before the view reaches a window — which
    /// is exactly when annotations are first configured.
    private var displayScale: CGFloat {
        traitCollection.displayScale > 0 ? traitCollection.displayScale : UIScreen.main.scale
    }
}
