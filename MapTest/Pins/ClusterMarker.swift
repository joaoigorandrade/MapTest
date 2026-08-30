//
//  ClusterMarker.swift
//  MapTest
//

import SwiftUI

struct ClusterMarker: View {
    let count: Int
    var size: CGFloat {
        switch count {
        case ..<10: 38
        case ..<50: 44
        default: 50
        }
    }

    var label: String {
        count > 999 ? "999+" : "\(count)"
    }

    var body: some View {
        Text(label)
            .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
            .monospacedDigit()
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .padding(.horizontal, 4)
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color.accentColor, in: .circle)
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 3, y: 1)
    }
}

#Preview {
    HStack(spacing: 12) {
        ClusterMarker(count: 2)
        ClusterMarker(count: 24)
        ClusterMarker(count: 137)
        ClusterMarker(count: 4200)
    }
    .padding()
}
