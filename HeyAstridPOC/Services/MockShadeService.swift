//  MockShadeService.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import Foundation

/// Returns foundation shade recommendations based on Fitzpatrick type + undertone.
final class MockShadeService {

    func fetchShades(for skinTone: SkinToneResult) async -> [ShadeRecommendation] {
        try? await Task.sleep(nanoseconds: 400_000_000)
        return Self.shades(for: skinTone)
    }

    // MARK: - Shade catalogue

    private static func shades(for tone: SkinToneResult) -> [ShadeRecommendation] {
        let key = "\(tone.fitzpatrickType)_\(tone.undertone)"
        print("💄 Fetching shades for key: \(key)")

        // Each entry: (shadeName, hex, matchScore, reason)
        typealias S = (String, String, Float, String)

        let map: [String: [S]] = [

            // ── Fitzpatrick I (very light) ────────────────────────────
            "I_warm": [
                ("Vanilla Cream",  "#FAE8D0", 0.97, "Soft warm ivory for the fairest warm-toned skin."),
                ("Warm Porcelain", "#F1D6B2", 0.93, "Delicate peachy warmth for Type I warm complexions."),
                ("Toasted Ivory",  "#E8C6A0", 0.88, "Golden ivory with a noticeably warmer finish."),
            ],
            "I_cool": [
                ("Porcelain",      "#F8EEE4", 0.97, "Pure cool porcelain for fair pink-toned skin."),
                ("Rose Ivory",     "#EFD8D2", 0.93, "Rosy ivory that softly balances redness."),
                ("Pale Blush",     "#E4C6C6", 0.88, "Cool blush-toned ivory for very fair skin."),
            ],
            "I_neutral": [
                ("Pearl",          "#F6EBE0", 0.97, "Balanced neutral pearl for fair skin."),
                ("Alabaster",      "#EADBCB", 0.93, "Classic alabaster with soft neutral balance."),
                ("Soft Ivory",     "#DDC7AE", 0.88, "Slightly deeper neutral ivory tone."),
            ],

            // ── Fitzpatrick II (light) ────────────────────────────────
            "II_warm": [
                ("Warm Sand",      "#EFD4A8", 0.97, "Golden sand with warm undertones."),
                ("Honey Beige",    "#E0B77F", 0.93, "Honey warmth for light warm complexions."),
                ("Nude Buff",      "#D1A067", 0.88, "Rich buff tone with golden warmth."),
            ],
            "II_cool": [
                ("Cool Linen",     "#EDD9C8", 0.97, "Cool linen for pink-based light skin."),
                ("Rose Beige",     "#DFC0B3", 0.93, "Muted rose beige with cool softness."),
                ("Soft Blush",     "#CFABA2", 0.88, "Visible cool blush tone for Type II cool."),
            ],
            "II_neutral": [
                ("Natural Ivory",  "#EDD9B8", 0.97, "Balanced ivory for neutral light skin."),
                ("Soft Beige",     "#DDBB92", 0.93, "True beige with neutral warmth."),
                ("Buff",           "#CDA57C", 0.88, "Slightly deeper buff for neutral undertones."),
            ],

            // ── Fitzpatrick III (medium) ─────────────────────────────
            "III_warm": [
                ("Golden Beige",   "#D4AA7A", 0.97, "Golden beige for medium warm skin."),
                ("Warm Honey",     "#BE8D58", 0.93, "Honey warmth with richer golden depth."),
                ("Caramel Beige",  "#A97442", 0.88, "Warm caramel-brown for medium skin."),
            ],
            "III_cool": [
                ("Cool Beige",     "#CFA882", 0.97, "Cool beige for medium pink-based skin."),
                ("Rose Sand",      "#B88868", 0.93, "Muted rose sand with cool depth."),
                ("Soft Mauve",     "#9F6F58", 0.88, "Visible mauve-beige undertone."),
            ],
            "III_neutral": [
                ("True Beige",     "#D2A882", 0.97, "Balanced beige for medium neutral skin."),
                ("Soft Tan",       "#B98A63", 0.93, "Natural tan with neutral balance."),
                ("Natural Bisque", "#9F734E", 0.88, "Deeper bisque for medium complexions."),
            ],

            // ── Fitzpatrick IV (olive / tan) ──────────────────────────
            "IV_warm": [
                ("Chai Latte",     "#C8864C", 0.97, "Warm golden-brown for olive warm skin."),
                ("Turmeric Glow",  "#AE6D34", 0.93, "Rich turmeric warmth with golden depth."),
                ("Golden Tan",     "#935620", 0.88, "Deep golden tan for warm olive tones."),
            ],
            "IV_cool": [
                ("Cool Tan",       "#B88860", 0.97, "Cool-toned tan for olive skin."),
                ("Rose Tan",       "#9D7052", 0.93, "Muted rose-tan with cooler depth."),
                ("Mauve Tan",      "#825841", 0.88, "Deep mauve-brown for cool olive skin."),
            ],
            "IV_neutral": [
                ("Warm Sand Tan",  "#BF8A55", 0.97, "Balanced sand tan for olive neutral skin."),
                ("Medium Beige",   "#A06F42", 0.93, "Neutral medium beige with depth."),
                ("Tawny",          "#83552F", 0.88, "Rich tawny brown for neutral olive tones."),
            ],

            // ── Fitzpatrick V (brown) ─────────────────────────────────
            "V_warm": [
                ("Deep Sandalwood","#9A6035", 0.97, "Warm sandalwood with golden richness."),
                ("Toffee",         "#7D4825", 0.93, "Rich toffee-brown for warm skin."),
                ("Bronze Brown",   "#603515", 0.88, "Deep bronze-brown with golden warmth."),
            ],
            "V_cool": [
                ("Cool Mocha",     "#8C5E40", 0.97, "Cool mocha for brown skin."),
                ("Rose Brown",     "#72472F", 0.93, "Muted rose-brown with cooler undertone."),
                ("Cocoa",          "#563222", 0.88, "Deep cocoa tone for cool brown skin."),
            ],
            "V_neutral": [
                ("Chestnut",       "#905C38", 0.97, "Balanced chestnut brown."),
                ("Umber",          "#714529", 0.93, "Classic umber with neutral depth."),
                ("Hazelnut",       "#56331C", 0.88, "Deep hazelnut brown for balanced skin."),
            ],

            // ── Fitzpatrick VI (deep) ─────────────────────────────────
            "VI_warm": [
                ("Espresso",       "#5C3418", 0.97, "Deep espresso for warm deep skin."),
                ("Dark Mocha",     "#3F2312", 0.93, "Rich mocha-brown with warmth."),
                ("Warm Ebony",     "#24130B", 0.88, "Very deep warm ebony tone."),
            ],
            "VI_cool": [
                ("Onyx",           "#4A2C1E", 0.97, "Cool onyx for deep cool skin."),
                ("Cool Espresso",  "#321C14", 0.93, "Dark cool espresso with muted undertone."),
                ("Ink",            "#1B0F0B", 0.88, "Near-black ink tone for very deep cool skin."),
            ],
            "VI_neutral": [
                ("Mahogany",       "#5A3420", 0.97, "Classic mahogany for deep neutral complexions."),
                ("Sable",          "#3F2416", 0.93, "Balanced sable brown for Type VI neutral skin."),
                ("Deep Ebony",     "#24130B", 0.88, "Rich deep ebony for very dark neutral complexions."),
            ],
        ]

        // Exact match
        if let list = map[key] {
            return list.map { ShadeRecommendation(shadeName: $0.0, hexColor: $0.1, matchScore: $0.2, reasonText: $0.3) }
        }

        // Fallback to neutral for same Fitzpatrick type
        let fallback = "\(tone.fitzpatrickType)_neutral"
        if let list = map[fallback] {
            return list.map { ShadeRecommendation(shadeName: $0.0, hexColor: $0.1, matchScore: $0.2 - 0.05, reasonText: $0.3) }
        }

        return []
    }
}