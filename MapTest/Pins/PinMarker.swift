//
//  PinMarker.swift
//  MapTest
//

import SwiftUI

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

    // Deliberately no `.drawingGroup()`: this view exists to be rasterized once by `ImageRenderer`,
    // which draws into a bitmap context, so the extra Metal pass buys nothing.

    private var content: Image {
        switch image {
        case .asset(let name): Image(name)
        case .symbol(let name): Image(systemName: name)
        }
    }
}
