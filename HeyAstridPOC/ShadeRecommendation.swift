//  ShadeRecommendation.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import Foundation

// MARK: - Skin Tone Result

struct SkinToneResult {
    /// Fitzpatrick scale type (e.g. "IV", "V", "VI")
    let fitzpatrickType: String
    /// Colour undertone: "warm", "cool", or "neutral"
    let undertone: String
    /// Analyser confidence in [0, 1]
    let confidence: Float
    /// ITA (Individual Typology Angle) in degrees
    let itaAngle: Float
}

// MARK: - Shade Recommendation

struct ShadeRecommendation: Identifiable {
    let id: UUID
    let shadeName: String
    /// Hex colour string e.g. "#D4A574"
    let hexColor: String
    /// Match score in [0, 1]
    let matchScore: Float
    let reasonText: String

    init(
        id: UUID = UUID(),
        shadeName: String,
        hexColor: String,
        matchScore: Float,
        reasonText: String
    ) {
        self.id = id
        self.shadeName = shadeName
        self.hexColor = hexColor
        self.matchScore = matchScore
        self.reasonText = reasonText
    }
}

// MARK: - Session State

enum ARSessionState: Equatable {
    case idle
    case requestingPermission
    case analyzing(message: String)
    case ready
    case error(String)

    var displayMessage: String {
        switch self {
        case .idle:                   return "Tap to start"
        case .requestingPermission:   return "Requesting camera…"
        case .analyzing(let msg):     return msg
        case .ready:                  return "Ready"
        case .error(let msg):         return msg
        }
    }
}