//  MockLipstickShadeService.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import Foundation

/// Returns lipstick shade recommendations based on Fitzpatrick type + undertone.
///
/// Input:  SkinToneResult  { fitzpatrickType, undertone }
/// Output: [ShadeRecommendation] { shadeName, hexColor, matchScore, reasonText }
///
/// Mapping rule:
///   • Fitzpatrick I–II  (light)       → nudes, light pinks, soft roses
///   • Fitzpatrick III   (medium-light) → mauves, dusty roses, warm berries
///   • Fitzpatrick IV    (olive/tan)    → warm reds, brick, terracotta
///   • Fitzpatrick V     (brown)        → deep berries, plums, rich reds
///   • Fitzpatrick VI    (deep)         → bold plums, wine, deep fuchsias
///
/// Undertone modifier:
///   • warm  → golden/peachy/orange bias
///   • cool  → blue/pink/purple bias
///   • neutral → balanced shade
final class MockLipstickShadeService {

    // MARK: - Public API

    /// - Parameter skinTone: Result from LiveSkinToneAnalyzer
    /// - Returns: 3 lipstick ShadeRecommendations sorted by match score
    func fetchLipstickShades(for skinTone: SkinToneResult) async -> [ShadeRecommendation] {
        try? await Task.sleep(nanoseconds: 300_000_000)
        return Self.shades(for: skinTone)
    }

    // MARK: - Lipstick Shade Catalogue

    private static func shades(for tone: SkinToneResult) -> [ShadeRecommendation] {
        let key = "\(tone.fitzpatrickType)_\(tone.undertone)"
        print("💋 Fetching lipstick shades for key: \(key)")

        typealias S = (String, String, Float, String)

        let map: [String: [S]] = [

            // ── Fitzpatrick I (very light) ────────────────────────────
            "I_warm": [
                ("Peachy Nude",    "#F4A68A", 0.97, "Warm peachy nude flatters fair warm-toned skin."),
                ("Apricot Bliss",  "#F08070", 0.93, "Soft apricot with a warm golden finish."),
                ("Coral Kiss",     "#EC6B55", 0.88, "Light coral that brightens very fair warm skin."),
            ],
            "I_cool": [
                ("Baby Pink",      "#F2A0B0", 0.97, "Soft baby pink for fair cool-toned complexions."),
                ("Sheer Rose",     "#EE8A9A", 0.93, "Cool sheer rose balances pink undertones."),
                ("Petal Blush",    "#EAA0AE", 0.88, "Delicate petal blush for Type I cool."),
            ],
            "I_neutral": [
                ("Soft Mauve",     "#D4889A", 0.97, "Balanced soft mauve for fair neutral skin."),
                ("Dusty Rose",     "#CC8090", 0.93, "Classic dusty rose suits all fair complexions."),
                ("Nude Pink",      "#E0A0A8", 0.88, "Clean nude pink for neutral Type I."),
            ],

            // ── Fitzpatrick II (light) ────────────────────────────────
            "II_warm": [
                ("Warm Nude",      "#D4826A", 0.97, "Creamy warm nude for light warm skin tones."),
                ("Peach Sorbet",   "#D07860", 0.93, "Fresh peach for light warm complexions."),
                ("Terracotta Lite","#CC7055", 0.88, "Light terracotta adds warmth to fair skin."),
            ],
            "II_cool": [
                ("Rose Petal",     "#C87888", 0.97, "Cool rose for light skin with pink undertones."),
                ("Carnation",      "#C47080", 0.93, "Muted carnation pink for Type II cool."),
                ("Berry Blush",    "#C06878", 0.88, "Subtle berry for cool light complexions."),
            ],
            "II_neutral": [
                ("Mauve-Rose",     "#CC7880", 0.97, "Balanced mauve-rose for neutral light skin."),
                ("Rosy Nude",      "#C87878", 0.93, "Neutral rosy nude for Type II."),
                ("Soft Berry",     "#C07075", 0.88, "Gentle berry hue for neutral light complexions."),
            ],

            // ── Fitzpatrick III (medium) ──────────────────────────────
            "III_warm": [
                ("Warm Berry",     "#B85840", 0.97, "Warm deep berry suits medium warm complexions."),
                ("Brick Red",      "#B45038", 0.93, "Earthy brick red complements olive warm skin."),
                ("Cinnamon",       "#B04830", 0.88, "Warm cinnamon for medium warm tones."),
            ],
            "III_cool": [
                ("Dusty Mauve",    "#A85870", 0.97, "Dusty mauve for medium skin with cool undertones."),
                ("Rosewood",       "#A45068", 0.93, "Deep rosewood for Type III cool."),
                ("Plum Blush",     "#A04860", 0.88, "Muted plum for cool medium complexions."),
            ],
            "III_neutral": [
                ("Mocha Rose",     "#B05860", 0.97, "Balanced mocha rose for neutral medium skin."),
                ("Fig Nude",       "#AC5458", 0.93, "Neutral fig nude for Type III."),
                ("Vintage Rose",   "#A85058", 0.88, "Classic vintage rose for neutral medium tones."),
            ],

            // ── Fitzpatrick IV (olive / tan) ──────────────────────────
            "IV_warm": [
                ("Terracotta",     "#A84030", 0.97, "Bold terracotta is iconic for olive warm skin."),
                ("Burnt Sienna",   "#A03828", 0.93, "Earthy burnt sienna for warm tan complexions."),
                ("Warm Crimson",   "#9C3428", 0.88, "Rich warm crimson flatters Type IV warm tones."),
            ],
            "IV_cool": [
                ("Deep Rose",      "#9C4058", 0.97, "Cool deep rose for olive tan with pink base."),
                ("Cherry Wine",    "#983C50", 0.93, "Cherry wine for Type IV cool complexions."),
                ("Mulberry",       "#943848", 0.88, "Muted mulberry for cool olive skin."),
            ],
            "IV_neutral": [
                ("Red Clay",       "#A04038", 0.97, "Balanced red clay for neutral olive/tan skin."),
                ("Brick Mauve",    "#9C3C40", 0.93, "Neutral brick-mauve for Type IV."),
                ("Victorian Rose", "#983840", 0.88, "Victorian rose for neutral warm-tan skin."),
            ],

            // ── Fitzpatrick V (brown) ─────────────────────────────────
            "V_warm": [
                ("Deep Terracotta","#8C2C18", 0.97, "Bold warm terracotta for rich brown skin."),
                ("Paprika",        "#882818", 0.93, "Vibrant paprika suits warm brown complexions."),
                ("Copper Red",     "#842418", 0.88, "Deep copper red for warm Type V tones."),
            ],
            "V_cool": [
                ("Dark Berry",     "#7C2840", 0.97, "Cool dark berry for brown skin with deep pink base."),
                ("Plum Wine",      "#782438", 0.93, "Rich plum wine for Type V cool."),
                ("Blackberry",     "#742030", 0.88, "Deep blackberry for cool brown complexions."),
            ],
            "V_neutral": [
                ("Deep Bordeaux",  "#842830", 0.97, "Classic deep bordeaux for neutral brown skin."),
                ("Dark Rosewood",  "#802430", 0.93, "Neutral dark rosewood for Type V."),
                ("Wine",           "#7C2028", 0.88, "True wine shade for neutral brown skin."),
            ],

            // ── Fitzpatrick VI (deep) ─────────────────────────────────
            "VI_warm": [
                ("Deep Plum",      "#5C1820", 0.97, "Bold deep plum make deep warm skin radiant."),
                ("Ruby Wine",      "#601820", 0.93, "Rich ruby wine for very deep warm complexions."),
                ("Dark Fuchsia",   "#641C28", 0.88, "Vibrant dark fuchsia for Type VI warm."),
            ],
            "VI_cool": [
                ("Midnight Plum",  "#501828", 0.97, "Cool midnight plum for deep skin with cool base."),
                ("Violet Wine",    "#4C1828", 0.93, "Deep violet wine for Type VI cool."),
                ("Aubergine",      "#481420", 0.88, "Rich aubergine for very deep cool complexions."),
            ],
            "VI_neutral": [
                ("Oxblood",        "#581820", 0.97, "Iconic oxblood for deep neutral complexions."),
                ("Dark Cherry",    "#541820", 0.93, "True dark cherry for Type VI neutral."),
                ("Noir Berry",     "#501820", 0.88, "Deep noir berry for neutral very dark skin."),
            ],
        ]

        // Exact key match
        if let list = map[key] {
            return list.map { ShadeRecommendation(shadeName: $0.0, hexColor: $0.1, matchScore: $0.2, reasonText: $0.3) }
        }

        // Fallback: same Fitzpatrick, neutral undertone
        let fallback = "\(tone.fitzpatrickType)_neutral"
        if let list = map[fallback] {
            return list.map { ShadeRecommendation(shadeName: $0.0, hexColor: $0.1, matchScore: $0.2 - 0.05, reasonText: $0.3) }
        }

        return []
    }
}