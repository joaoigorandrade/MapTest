//
//  PinAnnotationView.swift
//  MapTest
//

import MapKit
import SwiftUI

final class PinAnnotationView: MKAnnotationView {
    static let reuseIdentifier = "PinAnnotationView"
    private static let markerDiameter: CGFloat = 42
    private static let containerDiameter: CGFloat = 56
    private static let placeholderImage = PinImage.symbol("mappin")

    private let state = PinMarkerState(image: PinAnnotationView.placeholderImage)
    
    private lazy var host: UIHostingController<PinMarkerHost> = {
        let controller = UIHostingController(
            rootView: PinMarkerHost(state: state, size: Self.markerDiameter - 8)
        )
        controller.view.backgroundColor = .clear
        controller.view.clipsToBounds = false
        controller.view.isUserInteractionEnabled = false
        controller.view.frame = bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        return controller
    }()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
        frame = CGRect(x: 0, y: 0, width: Self.containerDiameter, height: Self.containerDiameter)
        collisionMode = .circle
        centerOffset = CGPoint(x: 0, y: -Self.markerDiameter / 2)
        addSubview(host.view)
        configure(for: annotation)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var annotation: MKAnnotation? {
        didSet { configure(for: annotation) }
    }

    private func configure(for annotation: MKAnnotation?) {
        guard let pin = (annotation as? MapPinAnnotation)?.pin else { return }
        state.image = pin.image
        state.isSelected = isSelected
    }

    override func setSelected(_ selected: Bool, animated: Bool) {
        super.setSelected(selected, animated: animated)
        guard state.isSelected != selected else { return }
        state.isSelected = isSelected
    }
}
