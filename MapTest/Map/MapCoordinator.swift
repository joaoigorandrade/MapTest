//
//  MapCoordinator.swift
//  MapTest
//
//  Created by Joao Igor de Andrade Oliveira on 27/08/26.
//

import QuartzCore
import UIKit
import MapKit
import Combine

@MainActor
final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
    /// Pins sharing this identifier are the ones MapKit is allowed to fold together.
    private static let clusteringIdentifier = "MapPin"

    /// How far one tap on a cluster may zoom in. A cluster of pins sitting on the same spot spans
    /// nothing at all, so without a ceiling the tap would slam the map to its closest zoom.
    private static let maximumClusterZoomStep: CLLocationDegrees = 4

    /// How long after a tap-to-deselect a selection of the same pin still counts as MapKit's echo
    /// rather than a new tap. Comfortably longer than the delay MapKit's own recognizer sits under.
    private static let suppressionWindow: TimeInterval = 0.5

    private var annotations: [Int: MapPinAnnotation] = [:]

    /// Mirrors the channel's selection, because `viewFor` needs it: the selected pin is the one pin
    /// that never joins a cluster.
    private var selectedPinID: Int?
    private var channel: MapChannel?
    private var cancellables: Set<AnyCancellable> = []

    /// The annotation view under the finger, resolved in `shouldReceive` and consumed by
    /// `handleTap`.
    private weak var tappedAnnotationView: MKAnnotationView?

    /// The pin a tap has just dropped. MapKit's own delayed tap lands after ours and would select it
    /// straight back, so `didSelect` turns that one selection away — see `suppressionWindow`.
    private weak var justDeselected: MapPinAnnotation?
    private var justDeselectedAt: TimeInterval = 0

    // MARK: - Channel

    func observe(_ channel: MapChannel, on mapView: MKMapView) {
        self.channel = channel
        cancellables.removeAll()

        channel.pins
            .sink { [weak self, weak mapView] pins in
                guard let self, let mapView else { return }
                self.syncAnnotations(with: pins, on: mapView)
            }
            .store(in: &cancellables)

        channel.selection
            .sink { [weak self, weak mapView] pinID in
                guard let self, let mapView else { return }
                self.applySelection(pinID, on: mapView)
            }
            .store(in: &cancellables)

        channel.camera
            .sink { [weak self, weak mapView] target in
                guard let self, let mapView else { return }
                self.apply(target, on: mapView)
            }
            .store(in: &cancellables)
    }

    // MARK: - Pins

    /// Reconciles the map's annotations with `pins` in a single pass, then hands MapKit one batched
    /// add and one batched remove — adding or removing annotations one at a time re-lays out the
    /// whole map each call.
    private func syncAnnotations(with pins: [MapPinItem], on mapView: MKMapView) {
        var synced: [Int: MapPinAnnotation] = [:]
        synced.reserveCapacity(pins.count)
        var toAdd: [MapPinAnnotation] = []
        var toRemove: [MapPinAnnotation] = []

        for pin in pins {
            guard synced[pin.id] == nil else { continue }

            // Taking the annotation out leaves only the dropped ones behind, so the removals fall
            // out of the same pass instead of needing a second set difference.
            guard let existing = annotations.removeValue(forKey: pin.id) else {
                let annotation = MapPinAnnotation(pin: pin)
                synced[pin.id] = annotation
                toAdd.append(annotation)
                continue
            }

            if existing.pin.image == pin.image {
                // Same artwork: move the annotation in place and MapKit keeps its rendered view.
                if existing.pin != pin { existing.update(to: pin) }
                synced[pin.id] = existing
            } else {
                // MapKit only builds an annotation view when the annotation joins the map, so new
                // artwork needs a new annotation to be drawn.
                let replacement = MapPinAnnotation(pin: pin)
                synced[pin.id] = replacement
                toRemove.append(existing)
                toAdd.append(replacement)
            }
        }

        toRemove.append(contentsOf: annotations.values)
        annotations = synced

        if !toRemove.isEmpty { mapView.removeAnnotations(toRemove) }
        if !toAdd.isEmpty { mapView.addAnnotations(toAdd) }

        reconcileSelection(on: mapView)
    }

    // MARK: - Selection

    /// Settles the selection against the pins that just landed: a pin that has left the map can't
    /// stay selected, and one that was rebuilt for new artwork left the map's selection behind with
    /// the annotation it replaced, so it has to be selected again.
    private func reconcileSelection(on mapView: MKMapView) {
        guard let selection = channel?.selection, let pinID = selection.value else { return }

        if annotations[pinID] == nil {
            selection.send(nil)
        } else {
            applySelection(pinID, on: mapView)
        }
    }

    /// Brings the map's selection in line with the channel's. Idempotent, so the selection the map
    /// itself sends back from `didSelect`/`didDeselect` lands here and stops.
    private func applySelection(_ pinID: Int?, on mapView: MKMapView) {
        if selectedPinID != pinID {
            let previous = selectedPinID
            selectedPinID = pinID
            declusterSelection(previous: previous, current: pinID, on: mapView)
        }

        let selected = mapView.selectedAnnotations.compactMap { $0 as? MapPinAnnotation }

        // Already in sync — either on the same single pin, or on nothing.
        if selected.count == 1, selected[0].pin.id == pinID { return }
        if pinID == nil, selected.isEmpty { return }

        guard let pinID else {
            selected.forEach { mapView.deselectAnnotation($0, animated: true) }
            return
        }

        // An unknown id leaves the map alone; `syncAnnotations` clears the selection when a pin goes.
        guard let annotation = annotations[pinID] else { return }

        selected
            .filter { $0 !== annotation }
            .forEach { mapView.deselectAnnotation($0, animated: false) }
        mapView.selectAnnotation(annotation, animated: true)
    }

    /// MapKit settles an annotation's clustering when it builds the view for it, and that answer
    /// depends on the selection — so a selection change has to make it build those views again.
    /// Taking the two affected pins off the map and putting them straight back is what forces it:
    /// the pin being selected leaves its cluster, the pin being dropped is free to rejoin one.
    ///
    /// The pin being selected is left alone when it is already standing on its own: it is the one
    /// the user just tapped, and its view is mid-animation — taking it off the map would replace it
    /// with a fresh view drawn in the final state, which reads as a snap instead of a lift.
    private func declusterSelection(previous: Int?, current: Int?, on mapView: MKMapView) {
        var affected = previous.flatMap { annotations[$0] }.map { [$0] } ?? []

        if let current, let annotation = annotations[current], isClustered(annotation, on: mapView) {
            affected.append(annotation)
        }
        guard !affected.isEmpty else { return }

        mapView.removeAnnotations(affected)
        mapView.addAnnotations(affected)
    }

    /// A pin with no view of its own is inside a cluster — or not on screen, where a rebuild costs
    /// nothing anyway.
    private func isClustered(_ annotation: MapPinAnnotation, on mapView: MKMapView) -> Bool {
        guard let view = mapView.view(for: annotation) else { return true }
        return view.cluster != nil
    }

    // MARK: - Clustering

    /// Opens a cluster by zooming to what's inside it, capped so one tap is always a step closer
    /// and never a jump to the maximum zoom.
    private func zoom(into cluster: MKClusterAnnotation, on mapView: MKMapView) {
        let bounds = cluster.memberAnnotations.reduce(MKMapRect.null) { rect, member in
            rect.union(MKMapRect(origin: MKMapPoint(member.coordinate), size: MKMapSize()))
        }
        guard !bounds.isNull else { return }

        let members = MKCoordinateRegion(bounds)
        let current = mapView.region.span
        let step = Self.maximumClusterZoomStep
        // Padded so the outermost pins don't land on the screen edge.
        let region = MKCoordinateRegion(
            center: members.center,
            span: MKCoordinateSpan(
                latitudeDelta: max(members.span.latitudeDelta * 1.3, current.latitudeDelta / step),
                longitudeDelta: max(members.span.longitudeDelta * 1.3, current.longitudeDelta / step)
            )
        )

        mapView.setRegion(mapView.regionThatFits(region), animated: true)
    }

    // MARK: - Camera

    private func apply(_ target: CameraTarget, on mapView: MKMapView) {
        switch target {
        case let .region(center, span, animated):
            mapView.setRegion(MKCoordinateRegion(center: center, span: span), animated: animated)
        }
    }

    // MARK: - MKMapViewDelegate

    /// MapKit calls its delegate mid-layout, so anything sent back into the channel from there lands
    /// inside a SwiftUI view update. Hop to the next main-loop turn instead.
    private func report(_ send: @escaping (MapChannel) -> Void) {
        guard let channel else { return }
        DispatchQueue.main.async { send(channel) }
    }

    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        let region = mapView.region
        report { $0.visibleRegion.send(region) }
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        if annotation is MKClusterAnnotation {
            return mapView.dequeueReusableAnnotationView(
                withIdentifier: ClusterAnnotationView.reuseIdentifier,
                for: annotation
            )
        }

        guard let pin = annotation as? MapPinAnnotation else { return nil }

        let view = mapView.dequeueReusableAnnotationView(
            withIdentifier: PinAnnotationView.reuseIdentifier,
            for: annotation
        )
        // A selection you can't see isn't one: the selected pin is kept out of every cluster.
        view.clusteringIdentifier = pin.pin.id == selectedPinID ? nil : Self.clusteringIdentifier
        return view
    }

    func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
        // A cluster isn't something to select — tapping one asks to see what's inside it. Our own
        // recognizer normally gets there first; this catches selections MapKit makes on its own.
        if let cluster = annotation as? MKClusterAnnotation {
            mapView.deselectAnnotation(cluster, animated: false)
            zoom(into: cluster, on: mapView)
            return
        }

        guard let annotation = annotation as? MapPinAnnotation else { return }

        // MapKit's delayed tap, arriving after our own already dropped this pin.
        if annotation === justDeselected, CACurrentMediaTime() - justDeselectedAt < Self.suppressionWindow {
            justDeselected = nil
            mapView.deselectAnnotation(annotation, animated: false)
            return
        }
        justDeselected = nil

        let pinID = annotation.pin.id
        report { $0.selection.send(pinID) }
    }

    func mapView(_ mapView: MKMapView, didDeselect annotation: MKAnnotation) {
        guard annotation is MapPinAnnotation else { return }
        report { [weak mapView] channel in
            // Another pin may have been selected in the same turn; only report a truly empty map.
            guard let mapView, mapView.selectedAnnotations.isEmpty else { return }
            channel.selection.send(nil)
        }
    }

    // MARK: - Tap

    /// MapKit's own tap-to-select waits on its double-tap-to-zoom recognizer before it fires, so a
    /// pin left through MapKit takes about a third of a second to look selected. This recognizer has
    /// no such dependency: it resolves the tapped annotation view itself and selects on touch-up.
    /// `shouldBeRequiredToFailBy` then puts MapKit's recognizer behind this one, so a tap that lands
    /// on a pin is ours alone and a tap on open map still reaches the map untouched.
    func makeTapGesture() -> UITapGestureRecognizer {
        let gesture = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        gesture.delegate = self
        gesture.cancelsTouchesInView = false
        return gesture
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        tappedAnnotationView = nil
        guard let mapView = gestureRecognizer.view as? MKMapView else { return false }

        // Hit-testing the map respects what is drawn on top, which `view(for:)` on its own doesn't.
        var view = mapView.hitTest(touch.location(in: mapView), with: nil)
        while let candidate = view, !(candidate is MKAnnotationView) {
            view = candidate.superview
        }

        guard let annotationView = view as? MKAnnotationView,
              annotationView.annotation is MapPinAnnotation || annotationView.annotation is MKClusterAnnotation
        else { return false }

        tappedAnnotationView = annotationView
        return true
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard let mapView = gesture.view as? MKMapView,
              let annotation = tappedAnnotationView?.annotation
        else { return }
        tappedAnnotationView = nil

        if let cluster = annotation as? MKClusterAnnotation {
            zoom(into: cluster, on: mapView)
            return
        }
        guard let pin = annotation as? MapPinAnnotation else { return }

        // A tap on the pin that is already selected is a request to drop it.
        if mapView.selectedAnnotations.contains(where: { $0 === pin }) {
            justDeselected = pin
            justDeselectedAt = CACurrentMediaTime()
            mapView.deselectAnnotation(pin, animated: true)
        } else {
            // Our tap always lands first, so clearing here means a real third tap that reselects the
            // pin is never mistaken for MapKit's echo of the second.
            justDeselected = nil
            mapView.selectAnnotation(pin, animated: true)
        }
    }

    /// Holds MapKit's delayed tap behind ours, so it can't re-run the selection we just settled.
    /// MapKit's tap recognizers don't hang off the `MKMapView` itself, so this can't be narrowed to
    /// recognizers sharing our view. It is narrowed by kind instead: only discrete recognizers wait
    /// on us, because making the map's pan or pinch wait would freeze a drag that starts on a pin
    /// until the finger lifts.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
        guard other !== gestureRecognizer else { return false }
        return !isContinuous(other)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        // Pan and pinch may run alongside us; another tap may not, or it undoes what ours just did.
        isContinuous(other)
    }

    private func isContinuous(_ gesture: UIGestureRecognizer) -> Bool {
        gesture is UIPanGestureRecognizer
            || gesture is UIPinchGestureRecognizer
            || gesture is UIRotationGestureRecognizer
            || gesture is UILongPressGestureRecognizer
    }
}
