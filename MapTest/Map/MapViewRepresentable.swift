//
//  MapViewRepresentable.swift
//  MapTest
//

import Combine
import MapKit
import SwiftUI

struct MapViewRepresentable: UIViewRepresentable {
    let channel: MapChannel
    let initialRegion: MKCoordinateRegion

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.pointOfInterestFilter = .excludingAll
        mapView.register(PinAnnotationView.self, forAnnotationViewWithReuseIdentifier: PinAnnotationView.reuseIdentifier)
        mapView.setRegion(initialRegion, animated: false)
        mapView.addGestureRecognizer(context.coordinator.makeDeselectGesture())
        context.coordinator.observe(channel, on: mapView)
        return mapView
    }

    /// Nothing to push: the map is driven entirely by the channel's subjects.
    func updateUIView(_ mapView: MKMapView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
}

@MainActor
final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
    private var annotations: [Int: MapPinAnnotation] = [:]
    private var channel: MapChannel?
    private var cancellables: Set<AnyCancellable> = []
    private weak var deselectCandidate: MKAnnotation?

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
                // The view caches its image per annotation, so new artwork needs a new annotation.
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

        clearSelectionIfDropped()
    }

    // MARK: - Selection

    /// A pin that has left the map can't stay selected.
    private func clearSelectionIfDropped() {
        guard let selection = channel?.selection,
              let selectedPinID = selection.value,
              annotations[selectedPinID] == nil
        else { return }

        selection.send(nil)
    }

    /// Brings the map's selection in line with the channel's. Idempotent, so the selection the map
    /// itself sends back from `didSelect`/`didDeselect` lands here and stops.
    private func applySelection(_ pinID: Int?, on mapView: MKMapView) {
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

    // MARK: - Camera

    private func apply(_ target: CameraTarget, on mapView: MKMapView) {
        switch target {
        case let .region(center, span, animated):
            mapView.setRegion(MKCoordinateRegion(center: center, span: span), animated: animated)
        case let .fit(pins, animated):
            let targets = pins.compactMap { annotations[$0.id] }
            guard !targets.isEmpty else { return }
            mapView.showAnnotations(targets, animated: animated)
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
        guard annotation is MapPinAnnotation else { return nil }
        return mapView.dequeueReusableAnnotationView(withIdentifier: PinAnnotationView.reuseIdentifier, for: annotation)
    }

    func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
        // A tap on the already-selected pin arrives as a re-selection; turn it into a deselection.
        if annotation === deselectCandidate {
            deselectCandidate = nil
            mapView.deselectAnnotation(annotation, animated: false)
            return
        }

        guard let pin = (annotation as? MapPinAnnotation)?.pin else { return }
        report { $0.selection.send(pin.id) }
    }

    func mapView(_ mapView: MKMapView, didDeselect annotation: MKAnnotation) {
        guard annotation is MapPinAnnotation else { return }
        report { [weak mapView] channel in
            // Another pin may have been selected in the same turn; only report a truly empty map.
            guard let mapView, mapView.selectedAnnotations.isEmpty else { return }
            channel.selection.send(nil)
        }
    }

    // MARK: - Tap-to-deselect

    func makeDeselectGesture() -> UITapGestureRecognizer {
        let gesture = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        gesture.delegate = self
        gesture.cancelsTouchesInView = false
        return gesture
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let mapView = gestureRecognizer.view as? MKMapView,
              let selected = mapView.selectedAnnotations.first,
              let view = mapView.view(for: selected),
              view.point(inside: touch.location(in: view), with: nil)
        else {
            deselectCandidate = nil
            return false
        }

        deselectCandidate = selected
        return true
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard let mapView = gesture.view as? MKMapView, let candidate = deselectCandidate else { return }
        mapView.deselectAnnotation(candidate, animated: true)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }
}
