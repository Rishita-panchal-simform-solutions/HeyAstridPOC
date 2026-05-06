import Foundation

// TODO: Replace with real API call

/// Returns a hard-coded catalogue of Indian beauty foundation shades.
final class MockShadeService {

    func fetchShades(for skinTone: SkinToneResult) async -> [ShadeRecommendation] {
        try? await Task.sleep(nanoseconds: 600_000_000)
        return Self.allShades(for: skinTone)
    }

    private static func allShades(for tone: SkinToneResult) -> [ShadeRecommendation] {
        let catalogue: [ShadeRecommendation] = [
            ShadeRecommendation(
                shadeName: "Deep Sandalwood",
                hexColor: "#8B5E3C",
                matchScore: matchScore(type: tone.fitzpatrickType, target: ["IV", "V"], base: 0.96),
                reasonText: "Rich sandalwood with a warm golden undertone — a classic for medium-deep complexions."
            ),
            ShadeRecommendation(
                shadeName: "Chai Latte",
                hexColor: "#A0694A",
                matchScore: matchScore(type: tone.fitzpatrickType, target: ["IV", "V", "VI"], base: 0.90),
                reasonText: "Warm chai hue that blends seamlessly on olive to deep skin."
            ),
            ShadeRecommendation(
                shadeName: "Mahogany Glow",
                hexColor: "#6B3A2A",
                matchScore: matchScore(type: tone.fitzpatrickType, target: ["V", "VI"], base: 0.88),
                reasonText: "Deep mahogany with a subtle rosy finish, perfect for Fitzpatrick V–VI."
            ),
            ShadeRecommendation(
                shadeName: "Turmeric Gold",
                hexColor: "#C8844E",
                matchScore: matchScore(type: tone.fitzpatrickType, target: ["IV"], base: 0.85),
                reasonText: "Vibrant turmeric-gold that brightens medium-deep tones beautifully."
            ),
            ShadeRecommendation(
                shadeName: "Midnight Bronze",
                hexColor: "#4A2D1E",
                matchScore: matchScore(type: tone.fitzpatrickType, target: ["VI"], base: 0.82),
                reasonText: "A deep bronze base ideal for very deep complexions with cool undertones."
            )
        ]
        return catalogue.sorted { $0.matchScore > $1.matchScore }
    }

    private static func matchScore(type: String, target: [String], base: Float) -> Float {
        target.contains(type) ? base : max(base - 0.20, 0.50)
    }
}
