//  LiveSkinToneAnalyzer.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import Foundation
import Vision
import CoreML
import CoreImage
import CoreVideo
import UIKit

// MARK: - Live Skin-Tone Analyzer (CoreML-powered)
//
// Full pipeline:
//   CVPixelBuffer (live camera frame)
//      │
//      ▼
//   Vision ──► VNDetectFaceRectanglesRequest → face bounding box
//      │
//      ▼
//   CIAreaAverage samples left + right cheek pixels
//      │
//      ▼
//   sRGB → CIE L*a*b*
//      │
//      ▼
//   SkinToneClassifier.mlmodel ──► skinToneLabel (e.g. "IV_warm")
//                               ──► classScores  (confidence per class)
//      │
//      ▼
//   SkinToneResult { fitzpatrickType, undertone, confidence, itaAngle }

final class LiveSkinToneAnalyzer {

    // MARK: - Cached resources for performance
    /// GPU-accelerated CIContext - reuse to avoid expensive recreation (~50ms savings)
    private let ciContext: CIContext = {
        let options: [CIContextOption: Any] = [
            .useSoftwareRenderer: false,
            .workingColorSpace: NSNull(),
            .cacheIntermediates: false
        ]
        return CIContext(options: options)
    }()
    
    /// Sequence request handler for faster repeated face detection
    private let sequenceHandler = VNSequenceRequestHandler()
    
    /// Cache last face rect to skip detection if face hasn't moved much
    private var lastFaceRect: CGRect?
    private var lastFaceTime: CFAbsoluteTime = 0
    private let faceCacheTimeout: CFAbsoluteTime = 2.0  // reuse face rect for 2s on-demand analysis
    
    // MARK: - CoreML model
    // Loaded dynamically from the bundle — no generated Swift class needed.
    // Xcode will auto-generate SkinToneClassifier.swift once you drag
    // SkinToneClassifier.mlmodel into the project, but the code below
    // compiles and runs even before that step.

    private let mlModel: MLModel? = {
        guard let url = Bundle.main.url(forResource: "SkinToneClassifier",
                                        withExtension: "mlmodelc") ??
                        Bundle.main.url(forResource: "SkinToneClassifier",
                                        withExtension: "mlmodel") else {
            print("[LiveSkinToneAnalyzer] ⚠️ SkinToneClassifier.mlmodel not found in bundle — using heuristic fallback")
            return nil
        }
        let config = MLModelConfiguration()
        config.computeUnits = .cpuAndNeuralEngine
        return try? MLModel(contentsOf: url, configuration: config)
    }()

    // MARK: - Public API

    /// Analyse the latest camera frame and return a `SkinToneResult`.
    /// Returns `nil` when no face is detected or no frame is available — callers
    /// should hide shade recommendations in that case.
    /// - Parameter frame: `CVPixelBuffer` from the front camera.
    func analyze(frame: CVPixelBuffer?) async -> SkinToneResult? {
        guard let frame else {
            print("[LiveSkinToneAnalyzer] No frame available")
            return nil
        }

        // Run entire pipeline on a background thread — never blocks UI
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self else { continuation.resume(returning: nil); return }
                self.detectFace(in: frame) { faceRect in
                    guard let faceRect else {
                        print("[LiveSkinToneAnalyzer] No face detected — shades will be hidden")
                        continuation.resume(returning: nil)
                        return
                    }
                    let lab = self.sampleLabColor(from: frame, faceRect: faceRect)
                    do {
                        let result = try self.runModel(L: lab.L, a: lab.a, b: lab.b)
                        continuation.resume(returning: result)
                    } catch {
                        print("[LiveSkinToneAnalyzer] CoreML error: \(error)")
                        continuation.resume(returning: self.heuristicResult(L: lab.L, a: lab.a, b: lab.b))
                    }
                }
            }
        }
    }

    // MARK: - CoreML Inference

    private func runModel(L: Float, a: Float, b: Float) throws -> SkinToneResult {
        guard let mlModel else {
            // Model not in bundle yet — use heuristic
            return heuristicResult(L: L, a: a, b: b)
        }

        // Build input feature provider (3 x MLMultiArray of shape [1])
        let Larr = try MLMultiArray(shape: [1], dataType: .double)
        let aarr = try MLMultiArray(shape: [1], dataType: .double)
        let barr = try MLMultiArray(shape: [1], dataType: .double)
        Larr[0] = NSNumber(value: Double(L))
        aarr[0] = NSNumber(value: Double(a))
        barr[0] = NSNumber(value: Double(b))

        let provider = try MLDictionaryFeatureProvider(dictionary: [
            "L_star": MLFeatureValue(multiArray: Larr),
            "a_star": MLFeatureValue(multiArray: aarr),
            "b_star": MLFeatureValue(multiArray: barr)
        ])

        let output = try mlModel.prediction(from: provider)

        // Read label output (String feature named "skinToneLabel")
        let label: String
        if let lv = output.featureValue(for: "skinToneLabel"),
           lv.type == .string, !lv.stringValue.isEmpty {
            label = lv.stringValue
        } else {
            // Fall back to heuristic if output format unexpected
            return heuristicResult(L: L, a: a, b: b)
        }

        // Read probability dictionary (named "classScores")
        var confidence: Float = 0.75
        if let pv = output.featureValue(for: "classScores"),
           let dict = pv.dictionaryValue as? [String: NSNumber] {
            confidence = Float(dict[label]?.doubleValue ?? 0.75)
        }

        // Parse "IV_warm" → fitzpatrickType + undertone
        let parts       = label.split(separator: "_", maxSplits: 1)
        let fitzpatrick = parts.count > 0 ? String(parts[0]) : "IV"
        let undertone   = parts.count > 1 ? String(parts[1]) : "neutral"
        let ita         = itaAngle(L: L, b: b)

        return SkinToneResult(
            fitzpatrickType: fitzpatrick,
            undertone: undertone,
            confidence: confidence,
            itaAngle: ita
        )
    }

    // MARK: - Face Detection (Vision)

    private func detectFace(in pixelBuffer: CVPixelBuffer,
                             completion: @escaping (CGRect?) -> Void) {
        // Check if we can reuse cached face rect (within 500ms)
        let now = CFAbsoluteTimeGetCurrent()
        if let cached = lastFaceRect, now - lastFaceTime < faceCacheTimeout {
            completion(cached)
            return
        }
        
        let request = VNDetectFaceRectanglesRequest { [weak self] request, _ in
            guard let obs = request.results as? [VNFaceObservation],
                  let face = obs.first else {
                self?.lastFaceRect = nil
                completion(nil)
                return
            }
            // Vision uses bottom-left origin → flip Y for CoreImage
            let box = face.boundingBox
            let flipped = CGRect(
                x: box.origin.x,
                y: 1 - box.origin.y - box.height,
                width: box.width,
                height: box.height
            )
            // Cache the result
            self?.lastFaceRect = flipped
            self?.lastFaceTime = CFAbsoluteTimeGetCurrent()
            completion(flipped)
        }
        
        // Use sequence handler for faster repeated detection
        do {
            try sequenceHandler.perform([request], on: pixelBuffer, orientation: .leftMirrored)
        } catch {
            // Fallback to standard handler
            let handler = VNImageRequestHandler(
                cvPixelBuffer: pixelBuffer,
                orientation: .leftMirrored,
                options: [:]
            )
            try? handler.perform([request])
        }
    }

    // MARK: - Pixel Sampling → CIE Lab

    private func sampleLabColor(from pixelBuffer: CVPixelBuffer,
                                 faceRect: CGRect) -> (L: Float, a: Float, b: Float) {
        let ci   = CIImage(cvPixelBuffer: pixelBuffer)
        let size = ci.extent

        // Map normalized face rect → pixel coordinates
        let fr = CGRect(
            x: faceRect.origin.x    * size.width,
            y: faceRect.origin.y    * size.height,
            width:  faceRect.width  * size.width,
            height: faceRect.height * size.height
        )

        // Left cheek:  10–300f face width, 40–55 0own
        let leftCheek = CGRect(
            x: fr.minX + fr.width * 0.10,
            y: fr.minY + fr.height * 0.40,
            width:  fr.width  * 0.20,
            height: fr.height * 0.15
        )
        // Right cheek: 65–850f face width, same vertical band
        let rightCheek = CGRect(
            x: fr.minX + fr.width * 0.65,
            y: fr.minY + fr.height * 0.40,
            width:  fr.width  * 0.20,
            height: fr.height * 0.15
        )

        let l = avgRGB(ci, in: leftCheek)
        let r = avgRGB(ci, in: rightCheek)
        let avg = (
            r: (l.r + r.r) / 2,
            g: (l.g + r.g) / 2,
            b: (l.b + r.b) / 2
        )
        return rgbToLab(r: avg.r, g: avg.g, b: avg.b)
    }

    /// `CIAreaAverage` → mean (R,G,B) in [0,1]
    private func avgRGB(_ image: CIImage,
                         in rect: CGRect) -> (r: Float, g: Float, b: Float) {
        let clamped = rect.intersection(image.extent)
        guard !clamped.isNull, !clamped.isEmpty else { return (0.5, 0.4, 0.35) }

        guard let filter = CIFilter(name: "CIAreaAverage") else { return (0.5, 0.4, 0.35) }
        filter.setValue(image.cropped(to: clamped), forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: clamped), forKey: "inputExtent")
        guard let out = filter.outputImage else { return (0.5, 0.4, 0.35) }

        // Use cached GPU-accelerated context instead of creating new one
        var px  = [UInt8](repeating: 0, count: 4)
        ciContext.render(out, toBitmap: &px, rowBytes: 4,
                   bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                   format: .RGBA8,
                   colorSpace: CGColorSpaceCreateDeviceRGB())

        return (Float(px[0]) / 255, Float(px[1]) / 255, Float(px[2]) / 255)
    }

    // MARK: - Color Math

    private func rgbToLab(r: Float, g: Float, b: Float) -> (L: Float, a: Float, b: Float) {
        func lin(_ c: Float) -> Float {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let rl = lin(r), gl = lin(g), bl = lin(b)

        let x = rl * 0.4124564 + gl * 0.3575761 + bl * 0.1804375
        let y = rl * 0.2126729 + gl * 0.7151522 + bl * 0.0721750
        let z = rl * 0.0193339 + gl * 0.1191920 + bl * 0.9503041

        func f(_ t: Float) -> Float {
            t > 0.008856 ? pow(t, 1.0 / 3.0) : 7.787 * t + 16.0 / 116.0
        }
        let fx = f(x / 0.95047), fy = f(y / 1.0), fz = f(z / 1.08883)
        return (L: 116 * fy - 16, a: 500 * (fx - fy), b: 200 * (fy - fz))
    }

    private func itaAngle(L: Float, b: Float) -> Float {
        guard abs(b) > 0.001 else { return L > 50 ? 90 : -90 }
        return atan2(L - 50, b) * (180.0 / .pi)
    }

    // MARK: - Heuristic fallback (used if CoreML throws)

    private func heuristicResult(L: Float, a: Float, b: Float) -> SkinToneResult {
        let ita  = itaAngle(L: L, b: b)
        let fitz: String
        switch ita {
        case let v where v > 55:  fitz = "I"
        case let v where v > 41:  fitz = "II"
        case let v where v > 28:  fitz = "III"
        case let v where v > 10:  fitz = "IV"
        case let v where v > -30: fitz = "V"
        default:                   fitz = "VI"
        }
        let tone = a > 5 && b > 10 ? "warm" : (a < -5 ? "cool" : "neutral")
        return SkinToneResult(fitzpatrickType: fitz, undertone: tone,
                              confidence: 0.65, itaAngle: ita)
    }

    private func fallback(_ reason: String) -> SkinToneResult {
        print("[LiveSkinToneAnalyzer] Fallback – \(reason)")
        return SkinToneResult(fitzpatrickType: "IV", undertone: "warm",
                              confidence: 0.5, itaAngle: 20.0)
    }

#if DEBUG
    // MARK: - Debug API

    /// Same as `analyze(frame:)` but also captures every intermediate value
    /// so the caller can display a `FramePreviewView` debug sheet.
    /// - Parameters:
    ///   - frame: CVPixelBuffer from the camera
    ///   - cheekPolygonsNormalized: Optional cheek region polygons in NORMALIZED Vision coords (0-1, y=0 at bottom).
    ///                              If provided, uses these for sampling instead of heuristic rectangles.
    func analyzeWithDebug(
        frame: CVPixelBuffer,
        cheekPolygonsNormalized: (left: [CGPoint]?, right: [CGPoint]?)? = nil
    ) async -> (result: SkinToneResult, debug: DebugFrameInfo) {

        let totalStartTime = CFAbsoluteTimeGetCurrent()
        var warnings: [String] = []

        // 1. Convert raw frame → UIImage for display (use cached context)
        let ciImage    = CIImage(cvPixelBuffer: frame)
        let frameImage: UIImage
        if let cg = ciContext.createCGImage(ciImage, from: ciImage.extent) {
            frameImage = UIImage(cgImage: cg)
        } else {
            frameImage = UIImage()
        }
        
        let size = ciImage.extent

        // 2. Analyze lighting conditions
        let lightingStartTime = CFAbsoluteTimeGetCurrent()
        let lightingCondition = analyzeLighting(ciImage)
        let lightingMs = (CFAbsoluteTimeGetCurrent() - lightingStartTime) * 1000
        
        if !lightingCondition.isAcceptable {
            warnings.append("⚠️ \(lightingCondition.rawValue) may affect accuracy")
        }

        // 3. Run face detection
        let faceStartTime = CFAbsoluteTimeGetCurrent()
        let faceRect = await withCheckedContinuation { (cont: CheckedContinuation<CGRect?, Never>) in
            detectFace(in: frame) { cont.resume(returning: $0) }
        }
        let faceDetectionMs = (CFAbsoluteTimeGetCurrent() - faceStartTime) * 1000

        // 4. If no face, return fallback with debug info
        guard let faceRect else {
            let fb = fallback("No face detected")
            
            let faceInfo = FaceDetectionInfo(
                faceDetected: false,
                faceConfidence: 0,
                faceRectNormalized: nil,
                faceArea: 0,
                faceCentered: false,
                faceDistance: "unknown",
                faceLandmarksCount: 0,
                cheeksVisible: false,
                skinPixelsDetected: 0,
                skinCoverage: 0
            )
            
            let perfTiming = PerformanceTiming(
                totalLatencyMs: (CFAbsoluteTimeGetCurrent() - totalStartTime) * 1000,
                faceDetectionMs: faceDetectionMs,
                landmarkDetectionMs: 0,
                colorSamplingMs: 0,
                labConversionMs: 0,
                mlInferenceMs: 0,
                lightingAnalysisMs: lightingMs,
                shadowAnalysisMs: 0,
                backgroundAnalysisMs: 0
            )
            
            let dbg = DebugFrameInfo(
                frameImage: frameImage, cheekImage: nil,
                rgbR: 0, rgbG: 0, rgbB: 0,
                labL: 0, labA: 0, labB: 0, itaDegrees: 0,
                mlLabel: "no_face", fitzpatrickType: fb.fitzpatrickType,
                undertone: fb.undertone, confidence: 0,
                leftCheekPolygon: nil, rightCheekPolygon: nil,
                usedLandmarkCheeks: false,
                lightingCondition: lightingCondition,
                shadowInfo: ShadowInfo(hasShadow: false, shadowIntensity: 0, leftCheekShadow: 0, rightCheekShadow: 0, asymmetryScore: 0, affectedArea: "N/A"),
                backgroundInfo: BackgroundInfo(hasInterference: false, edgePixelVariance: 0, faceBoundaryClarity: 0, dominantBackgroundHue: nil, colorCastDetected: false, estimatedObjectCount: 0),
                faceDetectionInfo: faceInfo,
                performanceTiming: perfTiming,
                processingStatus: .failed,
                statusMessage: "No face detected in frame",
                warnings: ["No face detected - please position face in view"])
            return (fb, dbg)
        }
        
        // 5. Analyze background around face
        let bgStartTime = CFAbsoluteTimeGetCurrent()
        let backgroundInfo = analyzeBackground(ciImage, faceRect: faceRect)
        let bgMs = (CFAbsoluteTimeGetCurrent() - bgStartTime) * 1000
        
        if backgroundInfo.impactsAccuracy {
            warnings.append("⚠️ Background interference may affect color accuracy")
        }
        
        // 6. Calculate face metrics
        let faceArea = Float(faceRect.width * faceRect.height)
        let faceCenterX = faceRect.midX
        let faceCenterY = faceRect.midY
        let faceCentered = faceCenterX > 0.25 && faceCenterX < 0.75 && faceCenterY > 0.25 && faceCenterY < 0.75
        
        let faceDistance: String
        if faceArea > 0.5 {
            faceDistance = "too_close"
            warnings.append("⚠️ Face may be too close to camera")
        } else if faceArea < 0.08 {
            faceDistance = "too_far"
            warnings.append("⚠️ Face may be too far from camera")
        } else {
            faceDistance = "optimal"
        }
        
        if !faceCentered {
            warnings.append("⚠️ Face not centered in frame")
        }

        // 7. Sample cheeks — use landmark polygons if available, otherwise fall back to heuristic rectangles
        let ci   = CIImage(cvPixelBuffer: frame)
        let fr   = CGRect(
            x: faceRect.origin.x    * size.width,
            y: faceRect.origin.y    * size.height,
            width:  faceRect.width  * size.width,
            height: faceRect.height * size.height)

        var avgR: Float = 0
        var avgG: Float = 0
        var avgB: Float = 0
        var cheekImage: UIImage?
        var leftPolygonNorm: [CGPoint]? = nil
        var rightPolygonNorm: [CGPoint]? = nil
        var usedLandmarks = false
        var leftCheekRGB: (r: Float, g: Float, b: Float) = (0, 0, 0)
        var rightCheekRGB: (r: Float, g: Float, b: Float) = (0, 0, 0)
        var skinPixelsDetected: Int = 0
        
        let landmarkStartTime = CFAbsoluteTimeGetCurrent()
        let cheeksAvailable = cheekPolygonsNormalized != nil
        let landmarkMs = cheeksAvailable ? (CFAbsoluteTimeGetCurrent() - landmarkStartTime) * 1000 : 0
        
        let colorSamplingStartTime = CFAbsoluteTimeGetCurrent()

        // Check if we have valid landmark-detected cheek polygons (in normalized Vision coords)
        if let cheeks = cheekPolygonsNormalized,
           let leftNormPts = cheeks.left, leftNormPts.count >= 3,
           let rightNormPts = cheeks.right, rightNormPts.count >= 3 {
            // Use landmark-detected cheek polygons for sampling
            usedLandmarks = true
            leftPolygonNorm = leftNormPts
            rightPolygonNorm = rightNormPts

            // Convert normalized Vision coords to CIImage pixel coords
            let leftPixelPts = leftNormPts.map { pt in
                CGPoint(x: pt.x * size.width, y: pt.y * size.height)
            }
            let rightPixelPts = rightNormPts.map { pt in
                CGPoint(x: pt.x * size.width, y: pt.y * size.height)
            }

            // Calculate polygon areas
            let leftArea = polygonArea(leftPixelPts)
            let rightArea = polygonArea(rightPixelPts)
            
            // Sample from both cheeks
            leftCheekRGB = avgRGBInPolygon(ci, polygon: leftPixelPts)
            rightCheekRGB = avgRGBInPolygon(ci, polygon: rightPixelPts)
            
            // Estimate skin pixels from polygon area
            skinPixelsDetected = Int((leftArea + rightArea) / 9) // stride of 3
            
            // Weight the larger cheek more heavily (70/30 blend)
            let largerWeight: Float = 0.7
            let smallerWeight: Float = 0.3
            
            if leftArea >= rightArea {
                avgR = leftCheekRGB.r * largerWeight + rightCheekRGB.r * smallerWeight
                avgG = leftCheekRGB.g * largerWeight + rightCheekRGB.g * smallerWeight
                avgB = leftCheekRGB.b * largerWeight + rightCheekRGB.b * smallerWeight
            } else {
                avgR = rightCheekRGB.r * largerWeight + leftCheekRGB.r * smallerWeight
                avgG = rightCheekRGB.g * largerWeight + leftCheekRGB.g * smallerWeight
                avgB = rightCheekRGB.b * largerWeight + leftCheekRGB.b * smallerWeight
            }

            // Create cheek image from larger polygon
            let largerCheekPts = leftArea >= rightArea ? leftPixelPts : rightPixelPts
            let boundingRect = boundingBox(of: largerCheekPts)
            if let cg = ciContext.createCGImage(ci.cropped(to: boundingRect), from: boundingRect) {
                cheekImage = UIImage(cgImage: cg)
            }

            print("[LiveSkinToneAnalyzer DEBUG] Using landmark-detected cheek regions (L: \(Int(leftArea))px², R: \(Int(rightArea))px²)")
        } else if let cheeks = cheekPolygonsNormalized,
                  let singleCheek = cheeks.left ?? cheeks.right, singleCheek.count >= 3 {
            // Only one cheek detected - use it alone
            usedLandmarks = true
            let isLeft = cheeks.left != nil
            if isLeft {
                leftPolygonNorm = singleCheek
            } else {
                rightPolygonNorm = singleCheek
            }
            
            let pixelPts = singleCheek.map { pt in
                CGPoint(x: pt.x * size.width, y: pt.y * size.height)
            }
            
            let rgb = avgRGBInPolygon(ci, polygon: pixelPts)
            if isLeft {
                leftCheekRGB = rgb
            } else {
                rightCheekRGB = rgb
            }
            avgR = rgb.r
            avgG = rgb.g
            avgB = rgb.b
            
            skinPixelsDetected = Int(polygonArea(pixelPts) / 9)
            
            let boundingRect = boundingBox(of: pixelPts)
            if let cg = ciContext.createCGImage(ci.cropped(to: boundingRect), from: boundingRect) {
                cheekImage = UIImage(cgImage: cg)
            }
            
            warnings.append("⚠️ Only one cheek detected - using single-cheek sampling")
            print("[LiveSkinToneAnalyzer DEBUG] Using single \(isLeft ? "L" : "R") cheek region (\(singleCheek.count) pts)")
        } else {
            // Fall back to heuristic rectangle sampling
            let leftCheek = CGRect(
                x: fr.minX + fr.width * 0.10,
                y: fr.minY + fr.height * 0.40,
                width:  fr.width  * 0.20,
                height: fr.height * 0.15)
            let rightCheek = CGRect(
                x: fr.minX + fr.width * 0.65,
                y: fr.minY + fr.height * 0.40,
                width:  fr.width  * 0.20,
                height: fr.height * 0.15)

            leftCheekRGB = avgRGB(ci, in: leftCheek)
            rightCheekRGB = avgRGB(ci, in: rightCheek)
            avgR = (leftCheekRGB.r + rightCheekRGB.r) / 2
            avgG = (leftCheekRGB.g + rightCheekRGB.g) / 2
            avgB = (leftCheekRGB.b + rightCheekRGB.b) / 2
            
            skinPixelsDetected = Int((leftCheek.width * leftCheek.height + rightCheek.width * rightCheek.height))

            // Convert heuristic rectangles to normalized coords for debug display
            leftPolygonNorm = [
                CGPoint(x: leftCheek.minX / size.width, y: leftCheek.minY / size.height),
                CGPoint(x: leftCheek.maxX / size.width, y: leftCheek.minY / size.height),
                CGPoint(x: leftCheek.maxX / size.width, y: leftCheek.maxY / size.height),
                CGPoint(x: leftCheek.minX / size.width, y: leftCheek.maxY / size.height)
            ]
            rightPolygonNorm = [
                CGPoint(x: rightCheek.minX / size.width, y: rightCheek.minY / size.height),
                CGPoint(x: rightCheek.maxX / size.width, y: rightCheek.minY / size.height),
                CGPoint(x: rightCheek.maxX / size.width, y: rightCheek.maxY / size.height),
                CGPoint(x: rightCheek.minX / size.width, y: rightCheek.maxY / size.height)
            ]

            if let cg = ciContext.createCGImage(ci.cropped(to: leftCheek), from: leftCheek) {
                cheekImage = UIImage(cgImage: cg)
            }

            print("[LiveSkinToneAnalyzer DEBUG] Using heuristic rectangle cheek regions")
        }
        
        let colorSamplingMs = (CFAbsoluteTimeGetCurrent() - colorSamplingStartTime) * 1000
        
        // 8. Analyze shadows between cheeks
        let shadowStartTime = CFAbsoluteTimeGetCurrent()
        let shadowInfo = analyzeShadows(leftCheekRGB: leftCheekRGB, rightCheekRGB: rightCheekRGB)
        let shadowMs = (CFAbsoluteTimeGetCurrent() - shadowStartTime) * 1000
        
        if shadowInfo.impactsAccuracy {
            warnings.append("⚠️ Significant shadow detected - may affect skin tone accuracy")
        }

        // 9. RGB → Lab
        let labStartTime = CFAbsoluteTimeGetCurrent()
        let lab    = rgbToLab(r: avgR, g: avgG, b: avgB)
        let ita    = itaAngle(L: lab.L, b: lab.b)
        let labMs = (CFAbsoluteTimeGetCurrent() - labStartTime) * 1000

        // 10. Run ML model
        let mlStartTime = CFAbsoluteTimeGetCurrent()
        let result: SkinToneResult
        let mlLabel: String
        var processingStatus: ProcessingStatus = .success
        
        do {
            result  = try runModel(L: lab.L, a: lab.a, b: lab.b)
            mlLabel = "\(result.fitzpatrickType)_\(result.undertone)"
        } catch {
            result  = heuristicResult(L: lab.L, a: lab.a, b: lab.b)
            mlLabel = "heuristic_fallback"
            processingStatus = .fallbackUsed
            warnings.append("⚠️ ML model unavailable - using heuristic fallback")
        }
        let mlMs = (CFAbsoluteTimeGetCurrent() - mlStartTime) * 1000
        
        let totalLatencyMs = (CFAbsoluteTimeGetCurrent() - totalStartTime) * 1000
        
        // Adjust processing status based on conditions
        if warnings.count > 2 {
            processingStatus = .partialSuccess
        }
        
        // Calculate skin coverage
        let expectedSkinPixels = Int(faceArea * Float(size.width * size.height) * 0.15) // ~15% of face area is cheeks
        let skinCoverage = min(Float(skinPixelsDetected) / max(Float(expectedSkinPixels), 1.0), 1.0)
        
        // Create face detection info
        let faceDetectionInfo = FaceDetectionInfo(
            faceDetected: true,
            faceConfidence: result.confidence,
            faceRectNormalized: faceRect,
            faceArea: faceArea,
            faceCentered: faceCentered,
            faceDistance: faceDistance,
            faceLandmarksCount: usedLandmarks ? 68 : 0,
            cheeksVisible: leftPolygonNorm != nil && rightPolygonNorm != nil,
            skinPixelsDetected: skinPixelsDetected,
            skinCoverage: skinCoverage
        )
        
        // Create performance timing info
        let perfTiming = PerformanceTiming(
            totalLatencyMs: totalLatencyMs,
            faceDetectionMs: faceDetectionMs,
            landmarkDetectionMs: landmarkMs,
            colorSamplingMs: colorSamplingMs,
            labConversionMs: labMs,
            mlInferenceMs: mlMs,
            lightingAnalysisMs: lightingMs,
            shadowAnalysisMs: shadowMs,
            backgroundAnalysisMs: bgMs
        )
        
        // Generate status message
        let statusMessage = generateStatusMessage(
            lightingCondition: lightingCondition,
            shadowInfo: shadowInfo,
            faceInfo: faceDetectionInfo,
            confidence: result.confidence
        )

        // 11. Pack everything into DebugFrameInfo
        let debug = DebugFrameInfo(
            frameImage: frameImage,
            cheekImage: cheekImage,
            rgbR: Int(avgR * 255), rgbG: Int(avgG * 255), rgbB: Int(avgB * 255),
            labL: lab.L, labA: lab.a, labB: lab.b,
            itaDegrees: ita,
            mlLabel: mlLabel,
            fitzpatrickType: result.fitzpatrickType,
            undertone: result.undertone,
            confidence: result.confidence,
            leftCheekPolygon: leftPolygonNorm,
            rightCheekPolygon: rightPolygonNorm,
            usedLandmarkCheeks: usedLandmarks,
            lightingCondition: lightingCondition,
            shadowInfo: shadowInfo,
            backgroundInfo: backgroundInfo,
            faceDetectionInfo: faceDetectionInfo,
            performanceTiming: perfTiming,
            processingStatus: processingStatus,
            statusMessage: statusMessage,
            warnings: warnings)

        print("[LiveSkinToneAnalyzer DEBUG] RGB:\(Int(avgR*255)),\(Int(avgG*255)),\(Int(avgB*255)) → Lab:(\(String(format:"%.1f",lab.L)), \(String(format:"%.1f",lab.a)), \(String(format:"%.1f",lab.b))) → \(mlLabel) (\(Int(result.confidence*100))%) [\(usedLandmarks ? "landmarks" : "heuristic")] [Total: \(String(format:"%.1f",totalLatencyMs))ms]")

        return (result, debug)
    }
    
    // MARK: - Lighting Analysis
    
    /// Analyze overall lighting conditions in the frame
    private func analyzeLighting(_ image: CIImage) -> LightingCondition {
        // Sample brightness from multiple regions
        let regions = [
            CGRect(x: image.extent.width * 0.25, y: image.extent.height * 0.25, width: image.extent.width * 0.5, height: image.extent.height * 0.5),
            CGRect(x: 0, y: 0, width: image.extent.width * 0.3, height: image.extent.height * 0.3),
            CGRect(x: image.extent.width * 0.7, y: image.extent.height * 0.7, width: image.extent.width * 0.3, height: image.extent.height * 0.3)
        ]
        
        var totalBrightness: Float = 0
        var sampleCount: Float = 0
        
        for region in regions {
            let rgb = avgRGB(image, in: region)
            let brightness = 0.299 * rgb.r + 0.587 * rgb.g + 0.114 * rgb.b
            totalBrightness += brightness
            sampleCount += 1
        }
        
        let avgBrightness = totalBrightness / max(sampleCount, 1)
        
        switch avgBrightness {
        case 0..<0.15: return .veryLow
        case 0.15..<0.30: return .low
        case 0.30..<0.70: return .normal
        case 0.70..<0.85: return .bright
        default: return .veryBright
        }
    }
    
    // MARK: - Shadow Analysis
    
    /// Analyze shadow presence by comparing left and right cheek colors
    private func analyzeShadows(leftCheekRGB: (r: Float, g: Float, b: Float), rightCheekRGB: (r: Float, g: Float, b: Float)) -> ShadowInfo {
        // Calculate brightness for each cheek
        let leftBrightness = 0.299 * leftCheekRGB.r + 0.587 * leftCheekRGB.g + 0.114 * leftCheekRGB.b
        let rightBrightness = 0.299 * rightCheekRGB.r + 0.587 * rightCheekRGB.g + 0.114 * rightCheekRGB.b
        
        // Calculate asymmetry (difference in brightness)
        let asymmetry = abs(leftBrightness - rightBrightness)
        
        // Determine which side has shadow
        let leftShadow = max(0, 0.5 - leftBrightness) * 2
        let rightShadow = max(0, 0.5 - rightBrightness) * 2
        
        // Overall shadow intensity (based on darker cheek)
        let overallShadow = max(leftShadow, rightShadow)
        
        // Determine affected area
        let affectedArea: String
        if asymmetry > 0.15 {
            affectedArea = leftBrightness < rightBrightness ? "Left cheek" : "Right cheek"
        } else if overallShadow > 0.3 {
            affectedArea = "Both cheeks (uniform shadow)"
        } else {
            affectedArea = "None"
        }
        
        return ShadowInfo(
            hasShadow: overallShadow > 0.2 || asymmetry > 0.1,
            shadowIntensity: overallShadow,
            leftCheekShadow: leftShadow,
            rightCheekShadow: rightShadow,
            asymmetryScore: asymmetry,
            affectedArea: affectedArea
        )
    }
    
    // MARK: - Background Analysis
    
    /// Analyze background around the face for interference
    private func analyzeBackground(_ image: CIImage, faceRect: CGRect) -> BackgroundInfo {
        let size = image.extent
        
        // Sample regions outside the face bounding box
        let borderWidth: CGFloat = 0.1 // 10% of image
        let facePixelRect = CGRect(
            x: faceRect.origin.x * size.width,
            y: faceRect.origin.y * size.height,
            width: faceRect.width * size.width,
            height: faceRect.height * size.height
        )
        
        // Sample colors from edges (top, bottom, left, right of face)
        var edgeColors: [(r: Float, g: Float, b: Float)] = []
        
        // Top edge
        let topRegion = CGRect(x: facePixelRect.minX, y: facePixelRect.maxY, width: facePixelRect.width, height: size.height * borderWidth)
        edgeColors.append(avgRGB(image, in: topRegion))
        
        // Bottom edge
        let bottomRegion = CGRect(x: facePixelRect.minX, y: max(0, facePixelRect.minY - size.height * borderWidth), width: facePixelRect.width, height: size.height * borderWidth)
        edgeColors.append(avgRGB(image, in: bottomRegion))
        
        // Left edge
        let leftRegion = CGRect(x: max(0, facePixelRect.minX - size.width * borderWidth), y: facePixelRect.minY, width: size.width * borderWidth, height: facePixelRect.height)
        edgeColors.append(avgRGB(image, in: leftRegion))
        
        // Right edge
        let rightRegion = CGRect(x: facePixelRect.maxX, y: facePixelRect.minY, width: size.width * borderWidth, height: facePixelRect.height)
        edgeColors.append(avgRGB(image, in: rightRegion))
        
        // Calculate variance in edge colors (high variance = cluttered background)
        var variance: Float = 0
        if edgeColors.count >= 2 {
            let avgR = edgeColors.map(\.r).reduce(0, +) / Float(edgeColors.count)
            let avgG = edgeColors.map(\.g).reduce(0, +) / Float(edgeColors.count)
            let avgB = edgeColors.map(\.b).reduce(0, +) / Float(edgeColors.count)
            
            for color in edgeColors {
                variance += pow(color.r - avgR, 2) + pow(color.g - avgG, 2) + pow(color.b - avgB, 2)
            }
            variance /= Float(edgeColors.count * 3)
        }
        
        // Check for color cast (strong color in background)
        let avgEdge = (
            r: edgeColors.map(\.r).reduce(0, +) / Float(max(edgeColors.count, 1)),
            g: edgeColors.map(\.g).reduce(0, +) / Float(max(edgeColors.count, 1)),
            b: edgeColors.map(\.b).reduce(0, +) / Float(max(edgeColors.count, 1))
        )
        let maxChannel = max(avgEdge.r, avgEdge.g, avgEdge.b)
        let minChannel = min(avgEdge.r, avgEdge.g, avgEdge.b)
        let colorCast = (maxChannel - minChannel) > 0.3
        
        // Calculate face boundary clarity (contrast between face and background)
        let faceBrightness = 0.299 * avgEdge.r + 0.587 * avgEdge.g + 0.114 * avgEdge.b
        let boundaryClarity = min(abs(faceBrightness - 0.5) * 2, 1.0)
        
        // Estimate object count based on variance
        let estimatedObjects = variance > 0.5 ? 3 : (variance > 0.3 ? 2 : (variance > 0.15 ? 1 : 0))
        
        return BackgroundInfo(
            hasInterference: variance > 0.2 || colorCast,
            edgePixelVariance: variance,
            faceBoundaryClarity: Float(boundaryClarity),
            dominantBackgroundHue: nil,
            colorCastDetected: colorCast,
            estimatedObjectCount: estimatedObjects
        )
    }
    
    // MARK: - Status Message Generation
    
    private func generateStatusMessage(lightingCondition: LightingCondition, shadowInfo: ShadowInfo, faceInfo: FaceDetectionInfo, confidence: Float) -> String {
        var messages: [String] = []
        
        // Lighting feedback
        switch lightingCondition {
        case .veryLow:
            messages.append("Very low light - move to brighter area")
        case .low:
            messages.append("Low light detected - results may vary")
        case .veryBright:
            messages.append("Overexposed - reduce direct light")
        default:
            break
        }
        
        // Shadow feedback
        if shadowInfo.impactsAccuracy {
            messages.append("Uneven lighting on face")
        }
        
        // Distance feedback
        if faceInfo.faceDistance != "optimal" {
            messages.append(faceInfo.distanceAdvice)
        }
        
        // Confidence feedback
        if confidence < 0.6 {
            messages.append("Low confidence - adjust positioning")
        }
        
        if messages.isEmpty {
            return "Analysis complete - conditions optimal"
        }
        
        return messages.joined(separator: " • ")
    }

    /// Sample average RGB from pixels inside a polygon region
    private func avgRGBInPolygon(_ image: CIImage, polygon: [CGPoint]) -> (r: Float, g: Float, b: Float) {
        guard polygon.count >= 3 else { return (0.5, 0.4, 0.35) }

        // Get bounding box of polygon
        let bounds = boundingBox(of: polygon)
        let clamped = bounds.intersection(image.extent)
        guard !clamped.isNull, !clamped.isEmpty else { return (0.5, 0.4, 0.35) }

        // Use cached context to read pixels
        guard let cgImage = ciContext.createCGImage(image.cropped(to: clamped), from: clamped) else {
            return (0.5, 0.4, 0.35)
        }

        guard let dataProvider = cgImage.dataProvider,
              let data = dataProvider.data,
              let bytes = CFDataGetBytePtr(data) else {
            return (0.5, 0.4, 0.35)
        }

        let bytesPerPixel = cgImage.bitsPerPixel / 8
        let bytesPerRow = cgImage.bytesPerRow
        let width = cgImage.width
        let height = cgImage.height

        // Detect BGRA vs RGBA
        let bitmapInfo = cgImage.bitmapInfo
        let byteOrder = bitmapInfo.intersection(.byteOrderMask)
        let isBGRA = (byteOrder == .byteOrder32Little)
        let rIdx = isBGRA ? 2 : 0
        let gIdx = 1
        let bIdx = isBGRA ? 0 : 2

        var totalR: Float = 0, totalG: Float = 0, totalB: Float = 0
        var count: Float = 0

        // Sample pixels inside the polygon (with stride for performance)
        let stride = 3
        for y in Swift.stride(from: 0, to: height, by: stride) {
            for x in Swift.stride(from: 0, to: width, by: stride) {
                // Convert local coords back to image coords
                let imgX = clamped.minX + CGFloat(x)
                let imgY = clamped.minY + CGFloat(y)
                let pt = CGPoint(x: imgX, y: imgY)

                guard pointInsidePolygon(pt, polygon: polygon) else { continue }

                let offset = y * bytesPerRow + x * bytesPerPixel
                let r = Float(bytes[offset + rIdx]) / 255.0
                let g = Float(bytes[offset + gIdx]) / 255.0
                let b = Float(bytes[offset + bIdx]) / 255.0

                // Skip very dark or very bright pixels
                let brightness = 0.299 * r + 0.587 * g + 0.114 * b
                guard brightness > 0.08 && brightness < 0.97 else { continue }

                totalR += r; totalG += g; totalB += b
                count += 1
            }
        }

        guard count > 30 else { return (0.5, 0.4, 0.35) }
        return (totalR / count, totalG / count, totalB / count)
    }

    /// Compute bounding box of a polygon
    private func boundingBox(of points: [CGPoint]) -> CGRect {
        guard !points.isEmpty else { return .zero }
        let minX = points.map(\.x).min()!
        let maxX = points.map(\.x).max()!
        let minY = points.map(\.y).min()!
        let maxY = points.map(\.y).max()!
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Calculate polygon area using the Shoelace formula
    private func polygonArea(_ points: [CGPoint]) -> CGFloat {
        guard points.count >= 3 else { return 0 }
        var area: CGFloat = 0
        var j = points.count - 1
        for i in 0 ..< points.count {
            area += (points[j].x + points[i].x) * (points[j].y - points[i].y)
            j = i
        }
        return abs(area / 2)
    }

    /// Ray-casting point-in-polygon test
    private func pointInsidePolygon(_ point: CGPoint, polygon: [CGPoint]) -> Bool {
        var inside = false
        var j = polygon.count - 1
        for i in 0 ..< polygon.count {
            let pi = polygon[i], pj = polygon[j]
            if ((pi.y > point.y) != (pj.y > point.y)) &&
               (point.x < (pj.x - pi.x) * (point.y - pi.y) / (pj.y - pi.y) + pi.x) {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
#endif
}

