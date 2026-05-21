//  DebugFrameInfo.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import Foundation
import UIKit

#if DEBUG

// MARK: - Lighting Condition

enum LightingCondition: String {
    case veryLow = "Very Low Light"
    case low = "Low Light"
    case normal = "Normal"
    case bright = "Bright"
    case veryBright = "Very Bright / Overexposed"
    
    var icon: String {
        switch self {
        case .veryLow: return "moon.fill"
        case .low: return "moon.haze.fill"
        case .normal: return "sun.min.fill"
        case .bright: return "sun.max.fill"
        case .veryBright: return "sun.max.trianglebadge.exclamationmark.fill"
        }
    }
    
    var color: String {
        switch self {
        case .veryLow: return "red"
        case .low: return "orange"
        case .normal: return "green"
        case .bright: return "yellow"
        case .veryBright: return "red"
        }
    }
    
    var isAcceptable: Bool {
        switch self {
        case .veryLow, .veryBright: return false
        case .low, .normal, .bright: return true
        }
    }
}

// MARK: - Shadow Detection

struct ShadowInfo {
    let hasShadow: Bool                  // Overall shadow presence
    let shadowIntensity: Float           // 0-1 scale
    let leftCheekShadow: Float           // Shadow level on left cheek (0-1)
    let rightCheekShadow: Float          // Shadow level on right cheek (0-1)
    let asymmetryScore: Float            // Difference between left/right (0-1, higher = more asymmetric)
    let affectedArea: String             // Description of affected area
    
    var severityString: String {
        switch shadowIntensity {
        case 0..<0.2: return "None"
        case 0.2..<0.4: return "Mild"
        case 0.4..<0.6: return "Moderate"
        case 0.6..<0.8: return "Significant"
        default: return "Heavy"
        }
    }
    
    var impactsAccuracy: Bool {
        shadowIntensity > 0.4 || asymmetryScore > 0.3
    }
}

// MARK: - Background Interference

struct BackgroundInfo {
    let hasInterference: Bool            // Objects/clutter detected near face
    let edgePixelVariance: Float         // High variance suggests cluttered background
    let faceBoundaryClarity: Float       // 0-1 how clearly face separates from background
    let dominantBackgroundHue: Float?    // Most common background color hue (nil if mixed)
    let colorCastDetected: Bool          // If background is casting color onto face
    let estimatedObjectCount: Int        // Rough estimate of distinct objects near face
    
    var interferenceLevel: String {
        switch edgePixelVariance {
        case 0..<0.15: return "Clear"
        case 0.15..<0.30: return "Minimal"
        case 0.30..<0.50: return "Moderate"
        default: return "High"
        }
    }
    
    var impactsAccuracy: Bool {
        hasInterference && (faceBoundaryClarity < 0.5 || colorCastDetected)
    }
}

// MARK: - Face Detection Status

struct FaceDetectionInfo {
    let faceDetected: Bool
    let faceConfidence: Float            // 0-1 confidence of face detection
    let faceRectNormalized: CGRect?      // Face bounding box (normalized coords)
    let faceArea: Float                  // Relative face area in frame (0-1)
    let faceCentered: Bool               // Is face reasonably centered
    let faceDistance: String             // "too_close", "optimal", "too_far"
    let faceLandmarksCount: Int          // Number of landmarks detected
    let cheeksVisible: Bool              // Both cheeks visible
    let skinPixelsDetected: Int          // Number of valid skin pixels sampled
    let skinCoverage: Float              // What percentage of expected area has skin (0-1)
    
    var qualityScore: Float {
        var score: Float = 0
        if faceDetected { score += 0.3 }
        score += faceConfidence * 0.2
        if faceCentered { score += 0.15 }
        if faceDistance == "optimal" { score += 0.15 }
        if cheeksVisible { score += 0.1 }
        score += min(skinCoverage, 1.0) * 0.1
        return min(score, 1.0)
    }
    
    var distanceAdvice: String {
        switch faceDistance {
        case "too_close": return "Move camera farther"
        case "too_far": return "Move camera closer"
        default: return "Good distance"
        }
    }
}

// MARK: - Performance Timing

struct PerformanceTiming {
    let totalLatencyMs: Double           // Total frame processing time
    let faceDetectionMs: Double          // Time for face detection
    let landmarkDetectionMs: Double      // Time for landmark detection
    let colorSamplingMs: Double          // Time for pixel sampling
    let labConversionMs: Double          // Time for RGB→Lab conversion
    let mlInferenceMs: Double            // Time for CoreML inference
    let lightingAnalysisMs: Double       // Time for lighting analysis
    let shadowAnalysisMs: Double         // Time for shadow detection
    let backgroundAnalysisMs: Double     // Time for background analysis
    
    var isRealTime: Bool { totalLatencyMs < 100 }
    
    var performanceGrade: String {
        switch totalLatencyMs {
        case 0..<50: return "Excellent"
        case 50..<100: return "Good"
        case 100..<200: return "Acceptable"
        case 200..<500: return "Slow"
        default: return "Poor"
        }
    }
    
    var fpsEstimate: Int {
        totalLatencyMs > 0 ? Int(1000.0 / totalLatencyMs) : 0
    }
}

// MARK: - Processing Status

enum ProcessingStatus: String {
    case success = "Success"
    case partialSuccess = "Partial Success"
    case fallbackUsed = "Fallback Used"
    case failed = "Failed"
    
    var icon: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .partialSuccess: return "exclamationmark.circle.fill"
        case .fallbackUsed: return "arrow.triangle.2.circlepath"
        case .failed: return "xmark.circle.fill"
        }
    }
}

// MARK: - Debug Frame Info

/// Carries all intermediate values produced while analysing one camera frame.
/// Used to render the `FramePreviewView` debug sheet.
struct DebugFrameInfo {
    let frameImage: UIImage              // the raw camera frame as a UIImage
    let cheekImage: UIImage?             // cropped cheek region (optional visualisation)

    // Color values at each stage
    let rgbR: Int                        // 0–255
    let rgbG: Int
    let rgbB: Int
    let labL: Float
    let labA: Float
    let labB: Float
    let itaDegrees: Float

    // ML result
    let mlLabel: String                  // e.g "IV_warm"
    let fitzpatrickType: String          // e.g "IV"
    let undertone: String                // e.g "warm"
    let confidence: Float                // 0–1
    
    // Cheek region data for visualization
    let leftCheekPolygon: [CGPoint]?     // normalized Vision coords (0-1, y=0 at bottom)
    let rightCheekPolygon: [CGPoint]?    // normalized Vision coords (0-1, y=0 at bottom)
    let usedLandmarkCheeks: Bool         // true if sampling used landmark-detected cheeks
    
    // NEW: Enhanced debug information
    let lightingCondition: LightingCondition
    let shadowInfo: ShadowInfo
    let backgroundInfo: BackgroundInfo
    let faceDetectionInfo: FaceDetectionInfo
    let performanceTiming: PerformanceTiming
    let processingStatus: ProcessingStatus
    let statusMessage: String            // Human-readable status/advice
    let warnings: [String]               // Any warnings generated during processing
    let timestamp: Date                  // When this frame was captured

    // Convenience display strings
    var rgbString: String  { "R:\(rgbR)  G:\(rgbG)  B:\(rgbB)" }
    var labString: String  { "L:\(String(format:"%.1f",labL))  a:\(String(format:"%.1f",labA))  b:\(String(format:"%.1f",labB))" }
    var itaString: String  { "\(String(format:"%.1f",itaDegrees))°" }
    var confidenceString: String { "\(Int(confidence * 100))%" }
    var cheekSourceString: String { usedLandmarkCheeks ? "Landmark-detected" : "Heuristic rectangle" }
    
    var overallQualityScore: Float {
        var score: Float = 0
        if lightingCondition.isAcceptable { score += 0.25 }
        if !shadowInfo.impactsAccuracy { score += 0.2 }
        if !backgroundInfo.impactsAccuracy { score += 0.15 }
        score += faceDetectionInfo.qualityScore * 0.25
        if performanceTiming.isRealTime { score += 0.1 }
        score += confidence * 0.05
        return min(score, 1.0)
    }
    
    var qualityGrade: String {
        switch overallQualityScore {
        case 0.8...1.0: return "Excellent"
        case 0.6..<0.8: return "Good"
        case 0.4..<0.6: return "Fair"
        case 0.2..<0.4: return "Poor"
        default: return "Very Poor"
        }
    }
    
    // Backwards-compatible initializer for existing code
    init(
        frameImage: UIImage,
        cheekImage: UIImage?,
        rgbR: Int, rgbG: Int, rgbB: Int,
        labL: Float, labA: Float, labB: Float,
        itaDegrees: Float,
        mlLabel: String,
        fitzpatrickType: String,
        undertone: String,
        confidence: Float,
        leftCheekPolygon: [CGPoint]?,
        rightCheekPolygon: [CGPoint]?,
        usedLandmarkCheeks: Bool
    ) {
        self.frameImage = frameImage
        self.cheekImage = cheekImage
        self.rgbR = rgbR
        self.rgbG = rgbG
        self.rgbB = rgbB
        self.labL = labL
        self.labA = labA
        self.labB = labB
        self.itaDegrees = itaDegrees
        self.mlLabel = mlLabel
        self.fitzpatrickType = fitzpatrickType
        self.undertone = undertone
        self.confidence = confidence
        self.leftCheekPolygon = leftCheekPolygon
        self.rightCheekPolygon = rightCheekPolygon
        self.usedLandmarkCheeks = usedLandmarkCheeks
        
        // Default values for new fields (legacy compatibility)
        self.lightingCondition = .normal
        self.shadowInfo = ShadowInfo(hasShadow: false, shadowIntensity: 0, leftCheekShadow: 0, rightCheekShadow: 0, asymmetryScore: 0, affectedArea: "None")
        self.backgroundInfo = BackgroundInfo(hasInterference: false, edgePixelVariance: 0, faceBoundaryClarity: 1.0, dominantBackgroundHue: nil, colorCastDetected: false, estimatedObjectCount: 0)
        self.faceDetectionInfo = FaceDetectionInfo(faceDetected: true, faceConfidence: confidence, faceRectNormalized: nil, faceArea: 0.3, faceCentered: true, faceDistance: "optimal", faceLandmarksCount: usedLandmarkCheeks ? 68 : 0, cheeksVisible: true, skinPixelsDetected: 500, skinCoverage: 0.8)
        self.performanceTiming = PerformanceTiming(totalLatencyMs: 0, faceDetectionMs: 0, landmarkDetectionMs: 0, colorSamplingMs: 0, labConversionMs: 0, mlInferenceMs: 0, lightingAnalysisMs: 0, shadowAnalysisMs: 0, backgroundAnalysisMs: 0)
        self.processingStatus = confidence > 0.5 ? .success : .partialSuccess
        self.statusMessage = "Analysis complete"
        self.warnings = []
        self.timestamp = Date()
    }
    
    // Full initializer with all new fields
    init(
        frameImage: UIImage,
        cheekImage: UIImage?,
        rgbR: Int, rgbG: Int, rgbB: Int,
        labL: Float, labA: Float, labB: Float,
        itaDegrees: Float,
        mlLabel: String,
        fitzpatrickType: String,
        undertone: String,
        confidence: Float,
        leftCheekPolygon: [CGPoint]?,
        rightCheekPolygon: [CGPoint]?,
        usedLandmarkCheeks: Bool,
        lightingCondition: LightingCondition,
        shadowInfo: ShadowInfo,
        backgroundInfo: BackgroundInfo,
        faceDetectionInfo: FaceDetectionInfo,
        performanceTiming: PerformanceTiming,
        processingStatus: ProcessingStatus,
        statusMessage: String,
        warnings: [String],
        timestamp: Date = Date()
    ) {
        self.frameImage = frameImage
        self.cheekImage = cheekImage
        self.rgbR = rgbR
        self.rgbG = rgbG
        self.rgbB = rgbB
        self.labL = labL
        self.labA = labA
        self.labB = labB
        self.itaDegrees = itaDegrees
        self.mlLabel = mlLabel
        self.fitzpatrickType = fitzpatrickType
        self.undertone = undertone
        self.confidence = confidence
        self.leftCheekPolygon = leftCheekPolygon
        self.rightCheekPolygon = rightCheekPolygon
        self.usedLandmarkCheeks = usedLandmarkCheeks
        self.lightingCondition = lightingCondition
        self.shadowInfo = shadowInfo
        self.backgroundInfo = backgroundInfo
        self.faceDetectionInfo = faceDetectionInfo
        self.performanceTiming = performanceTiming
        self.processingStatus = processingStatus
        self.statusMessage = statusMessage
        self.warnings = warnings
        self.timestamp = timestamp
    }
}
#endif
