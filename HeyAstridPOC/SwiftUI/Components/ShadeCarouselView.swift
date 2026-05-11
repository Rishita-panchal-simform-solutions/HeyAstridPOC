//  ShadeCarouselView.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI

// MARK: - Shade Carousel

/// A horizontal scrolling carousel of foundation shade swatches.
struct ShadeCarouselView: View {

    let shades: [ShadeRecommendation]
    @Binding var activeShade: ShadeRecommendation?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(shades) { shade in
                    ShadeSwatchView(
                        shade: shade,
                        isSelected: activeShade?.id == shade.id
                    )
                    .onTapGesture { activeShade = shade }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial)
    }
}

// MARK: - Individual Swatch

struct ShadeSwatchView: View {
    let shade: ShadeRecommendation
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            // Colour circle
            ZStack {
                Circle()
                    .fill(Color(hex: shade.hexColor))
                    .frame(width: 52, height: 52)
                    .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)

                if isSelected {
                    Circle()
                        .strokeBorder(Color.white, lineWidth: 3)
                        .frame(width: 52, height: 52)
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .scaleEffect(isSelected ? 1.1 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)

            // Shade name
            Text(shade.shadeName)
                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 64)

            // Match score badge
            Text("\(Int(shade.matchScore * 100))%")
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(isSelected ? .yellow : .white.opacity(0.7))
        }
    }
}

// MARK: - Shade Detail Card

struct ShadeDetailCard: View {
    let shade: ShadeRecommendation

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color(hex: shade.hexColor))
                .frame(width: 40, height: 40)
                .shadow(color: .black.opacity(0.15), radius: 3)

            VStack(alignment: .leading, spacing: 2) {
                Text(shade.shadeName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                Text(shade.reasonText)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.8))
                    .lineLimit(2)
            }

            Spacer()

            Text("\(Int(shade.matchScore * 100))% match")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.yellow)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .cornerRadius(12)
        .padding(.horizontal, 16)
    }
}

// MARK: - Color Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255,
                            (int >> 8) * 17,
                            (int >> 4 & 0xF) * 17,
                            (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255,
                            int >> 16,
                            int >> 8 & 0xFF,
                            int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24,
                            int >> 16 & 0xFF,
                            int >> 8 & 0xFF,
                            int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
