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

        return await withCheckedContinuation { continuation in
            detectFace(in: frame) { [weak self] faceRect in
                guard let self else { return }

                guard let faceRect else {
                    print("[LiveSkinToneAnalyzer] No face detected — shades will be hidden")
                    continuation.resume(returning: nil)
                    return
                }

                // Sample cheek pixels → Lab color
                let lab = self.sampleLabColor(from: frame, faceRect: faceRect)

                // Run CoreML model
                do {
                    let result = try self.runModel(L: lab.L, a: lab.a, b: lab.b)
                    continuation.resume(returning: result)
                } catch {
                    print("[LiveSkinToneAnalyzer] CoreML error: \(error)")
                    // Fall back to heuristic on model error
                    let result = self.heuristicResult(L: lab.L, a: lab.a, b: lab.b)
                    continuation.resume(returning: result)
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
        let request = VNDetectFaceRectanglesRequest { request, _ in
            guard let obs = request.results as? [VNFaceObservation],
                  let face = obs.first else {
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
            completion(flipped)
        }

        let handler = VNImageRequestHandler(
            cvPixelBuffer: pixelBuffer,
            orientation: .leftMirrored,
            options: [:]
        )
        try? handler.perform([request])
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

        let ctx = CIContext(options: [.workingColorSpace: NSNull()])
        var px  = [UInt8](repeating: 0, count: 4)
        ctx.render(out, toBitmap: &px, rowBytes: 4,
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
    func analyzeWithDebug(frame: CVPixelBuffer) async -> (result: SkinToneResult, debug: DebugFrameInfo) {

        // 1. Convert raw frame → UIImage for display
        let ciImage    = CIImage(cvPixelBuffer: frame)
        let ctx        = CIContext()
        let frameImage: UIImage
        if let cg = ctx.createCGImage(ciImage, from: ciImage.extent) {
            frameImage = UIImage(cgImage: cg)
        } else {
            frameImage = UIImage()
        }

        // 2. Run face detection
        let faceRect = await withCheckedContinuation { (cont: CheckedContinuation<CGRect?, Never>) in
            detectFace(in: frame) { cont.resume(returning: $0) }
        }

        // 3. If no face, return fallback with debug info showing zeros
        guard let faceRect else {
            let fb = fallback("No face detected")
            let dbg = DebugFrameInfo(
                frameImage: frameImage, cheekImage: nil,
                rgbR: 0, rgbG: 0, rgbB: 0,
                labL: 0, labA: 0, labB: 0, itaDegrees: 0,
                mlLabel: "no_face", fitzpatrickType: fb.fitzpatrickType,
                undertone: fb.undertone, confidence: 0)
            return (fb, dbg)
        }

        // 4. Sample cheeks — also produce a cropped cheek UIImage
        let ci   = CIImage(cvPixelBuffer: frame)
        let size = ci.extent
        let fr   = CGRect(
            x: faceRect.origin.x    * size.width,
            y: faceRect.origin.y    * size.height,
            width:  faceRect.width  * size.width,
            height: faceRect.height * size.height)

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

        let lRGB = avgRGB(ci, in: leftCheek)
        let rRGB = avgRGB(ci, in: rightCheek)
        let avgR = (lRGB.r + rRGB.r) / 2
        let avgG = (lRGB.g + rRGB.g) / 2
        let avgB = (lRGB.b + rRGB.b) / 2

        // Cropped cheek image (left cheek area from full frame)
        var cheekImage: UIImage?
        if let cg = ctx.createCGImage(ci.cropped(to: leftCheek), from: leftCheek) {
            cheekImage = UIImage(cgImage: cg)
        }

        // 5. RGB → Lab
        let lab    = rgbToLab(r: avgR, g: avgG, b: avgB)
        let ita    = itaAngle(L: lab.L, b: lab.b)

        // 6. Run ML model
        let result: SkinToneResult
        let mlLabel: String
        do {
            result  = try runModel(L: lab.L, a: lab.a, b: lab.b)
            mlLabel = "\(result.fitzpatrickType)_\(result.undertone)"
        } catch {
            result  = heuristicResult(L: lab.L, a: lab.a, b: lab.b)
            mlLabel = "heuristic_fallback"
        }

        // 7. Pack everything into DebugFrameInfo
        let debug = DebugFrameInfo(
            frameImage: frameImage,
            cheekImage: cheekImage,
            rgbR: Int(avgR * 255), rgbG: Int(avgG * 255), rgbB: Int(avgB * 255),
            labL: lab.L, labA: lab.a, labB: lab.b,
            itaDegrees: ita,
            mlLabel: mlLabel,
            fitzpatrickType: result.fitzpatrickType,
            undertone: result.undertone,
            confidence: result.confidence)

        print("[LiveSkinToneAnalyzer DEBUG] RGB:\(Int(avgR*255)),\(Int(avgG*255)),\(Int(avgB*255)) → Lab:(\(String(format:"%.1f",lab.L)), \(String(format:"%.1f",lab.a)), \(String(format:"%.1f",lab.b))) → \(mlLabel) (\(Int(result.confidence*100))%)")

        return (result, debug)
    }
#endif
}

