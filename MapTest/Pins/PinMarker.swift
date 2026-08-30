//
//  PinMarker.swift
//  MapTest
//

import Combine
import SwiftUI

final class PinMarkerState: ObservableObject {
    @Published var image: PinImage
    @Published var isSelected: Bool

    init(image: PinImage, isSelected: Bool = false) {
        self.image = image
        self.isSelected = isSelected
    }
}

struct PinMarker: View {
    let image: PinImage
    var isSelected: Bool = false
    var size: CGFloat = 36

    var body: some View {
        content
            .resizable()
            .scaledToFill()
            .foregroundStyle(isSelected ? .white : .primary)
            .frame(width: size, height: size)
            .clipShape(.circle)
            .padding(3)
            .background(isSelected ? Color.accentColor : Color(.systemBackground), in: .circle)
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 3, y: 1)
    }

    private var content: Image {
        switch image {
        case .asset(let name): Image(name)
        case .symbol(let name): Image(systemName: name)
        }
    }
}

struct PinMarkerHost: View {
    @ObservedObject var state: PinMarkerState
    var size: CGFloat

    var body: some View {
        PinMarker(image: state.image, isSelected: state.isSelected, size: size)
            .scaleEffect(state.isSelected ? 1.22 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.62),
                       value: state.isSelected)
    }
}

#Preview {
    HStack(spacing: 12) {
        PinMarker(image: .symbol("fork.knife"), isSelected: false, size: 34)
        PinMarker(image: .symbol("fork.knife"), isSelected: true, size: 34)
    }
    .padding()
}
