//  ARTryOnViewModel.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import Foundation
import Combine
import BNBSdkApi
import UIKit
import CoreVideo

@MainActor
final class ARTryOnViewModel: ObservableObject {

    // MARK: - Published State

    @Published private(set) var sessionState: ARSessionState = .idle
    @Published private(set) var recommendedShades: [ShadeRecommendation] = []
    @Published var activeShade: ShadeRecommendation?
    @Published private(set) var recommendedLipstickShades: [ShadeRecommendation] = []
    @Published var activeLipstickShade: ShadeRecommendation?
    @Published private(set) var skinToneResult: SkinToneResult?

#if DEBUG
    @Published var debugFrameInfo: DebugFrameInfo? = nil
#endif

    // MARK: - Dependencies

    /// Real pixel-based analyzer — reads the live camera frame,
    /// detects the face via Vision, samples cheek pixels, and computes
    /// the ITA angle to determine Fitzpatrick type + undertone.
    private let analyzer = LiveSkinToneAnalyzer()
    private let shadeService = MockShadeService()
    private let lipstickService = MockLipstickShadeService()

    /// Injected so the ViewModel can pull the latest camera frame when analysis starts.
    /// Uses Banuba CameraManager (same as BeautyView) so we can also apply effects.
    weak var cameraManager: CameraManager?

    // MARK: - Session Lifecycle

    /// Starts the analysis pipeline:
    ///   1. Waits until the camera produces a frame with a detectable face.
    ///   2. Passes that live frame to `LiveSkinToneAnalyzer`.
    ///   3. Uses the result to fetch matching shade recommendations.
    func startSession() {
        guard sessionState == .idle || {
            if case .error = sessionState { return true }
            return false
        }() else { return }

        Task {            // Clear any previous results before starting fresh
            recommendedShades = []
            activeShade = nil
            skinToneResult = nil
            // ── Step 1: Wait for a valid camera frame ─────────────────────────
            sessionState = .analyzing(message: "Looking for face…")

            // Poll up to 5 seconds for Banuba to produce a rendered frame
            var frame = snapshotPixelBuffer()
            var attempts = 0
            while frame == nil && attempts < 10 {
                try? await Task.sleep(nanoseconds: 500_000_000)  // 0.5s
                frame = snapshotPixelBuffer()
                attempts += 1
            }

            guard frame != nil else {
                sessionState = .error("Camera not ready. Tap ↺ to retry.")
                return
            }

            // ── Step 2: Analyse skin tone from the live frame ─────────────────
            // LiveSkinToneAnalyzer runs Vision face detection + pixel sampling
            sessionState = .analyzing(message: "Analysing skin tone…")
            guard let toneResult = await analyzer.analyze(frame: frame) else {
                // No face detected — clear any previous shades and show error
                recommendedShades = []
                activeShade = nil
                skinToneResult = nil
                sessionState = .error("No face detected. Tap ↺ to retry.")
                return
            }
            skinToneResult = toneResult

            // ── Step 3: Fetch shade recommendations ───────────────────────────
            sessionState = .analyzing(message: "Finding your shades…")
            async let contourShades  = shadeService.fetchShades(for: toneResult)
            async let lipstickShades = lipstickService.fetchLipstickShades(for: toneResult)
            let (shades, lipShades)  = await (contourShades, lipstickShades)

            recommendedShades        = shades
            activeShade              = nil
            recommendedLipstickShades = lipShades
            activeLipstickShade      = nil

            // ── Step 4: Effects are applied only when the user taps a shade ──

            sessionState = .ready
        }
    }

    /// Switches the active shade and applies it live on the face.
    func switchShade(to shade: ShadeRecommendation) {
        activeShade = shade
        // ARTryOnView's .onChange(of: activeShade) triggers applyContouringShade
    }

    /// Switches the active lipstick shade and applies it live on the lips.
    func switchLipstickShade(to shade: ShadeRecommendation) {
        activeLipstickShade = shade
        // ARTryOnView's .onChange(of: activeLipstickShade) triggers applyLipstickShade
    }

    /// Applies the selected shade as a matt lipstick effect live on lips via Banuba Lips.matt.
    func applyLipstickShade(_ shade: ShadeRecommendation, using cameraManager: CameraManager) {
        guard let color = UIColor(hex: shade.hexColor) else {
            print("[ARTryOnViewModel] ⚠️ Could not parse lipstick hex: \(shade.hexColor)")
            return
        }
        let colorString = color.getColorStringRepresentation(withAlpha: 0.7)
        cameraManager.callJsMethod("Lips.matt", params: colorString)
        print("[ARTryOnViewModel] ✅ Lipstick applied: \(shade.shadeName) hex:\(shade.hexColor) → \(colorString)")
    }

    /// Applies the selected shade as a contouring effect live on face via Banuba Makeup.contour.
    /// Mirrors BeautyView's Contouring implementation (colorMethod: "Makeup.contour").
    func applyContouringShade(_ shade: ShadeRecommendation, using cameraManager: CameraManager) {
        guard let color = UIColor(hex: shade.hexColor) else {
            print("[ARTryOnViewModel] ⚠️ Could not parse hex color: \(shade.hexColor)")
            return
        }
        let colorString = color.getColorStringRepresentation(withAlpha: 0.5)
        cameraManager.callJsMethod("Makeup.contour", params: colorString)
        print("[ARTryOnViewModel] ✅ Contouring applied: \(shade.shadeName) hex:\(shade.hexColor) → \(colorString)")
    }

    /// Clears every default effect the Makeup config.js applies on load
    /// (lipstick, contour, blush, foundation, morphing, etc.).
    /// Call this once after the Makeup effect is ready.
    func clearAllMakeupEffects() {
        guard let cm = cameraManager else { return }
        cm.callJsMethod("Makeup.clear",       params: "")
        cm.callJsMethod("Lips.clear",         params: "")
        cm.callJsMethod("Skin.clear",         params: "")
        cm.callJsMethod("FaceMorph.clear",    params: "")
        cm.callJsMethod("Hair.clear",         params: "")
        cm.callJsMethod("Eyes.clear",         params: "")
        cm.callJsMethod("Teeth.whitening",    params: "0")
        cm.callJsMethod("Eyes.whitening",     params: "0")
        cm.callJsMethod("Eyes.flare",         params: "0")
        cm.callJsMethod("Softlight.strength", params: "0")
        cm.callJsMethod("Skin.softening",     params: "0")
        print("[ARTryOnViewModel] 🧹 All default Makeup effects cleared")
    }

    /// Resets the session and clears Banuba contouring effect.
    func resetSession() {
        clearAllMakeupEffects()
        sessionState = .idle
        recommendedShades = []
        activeShade = nil
        recommendedLipstickShades = []
        activeLipstickShade = nil
        skinToneResult = nil
    }

    // MARK: - Frame Capture (Banuba snapshot → CVPixelBuffer)

    /// Captures the current Banuba rendered frame as a CVPixelBuffer for skin analysis.
    private func snapshotPixelBuffer() -> CVPixelBuffer? {
        guard let image = cameraManager?.snapshotRenderedFrame(),
              let cgImage = image.cgImage else { return nil }

        let width  = cgImage.width
        let height = cgImage.height
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey:       true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]
        var pb: CVPixelBuffer?
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                                  kCVPixelFormatType_32ARGB,
                                  attrs as CFDictionary, &pb) == kCVReturnSuccess,
              let pixelBuffer = pb else { return nil }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: width, height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        )
        ctx?.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        return pixelBuffer
    }

#if DEBUG
    func captureCurrentFrame() {
        guard let frame = snapshotPixelBuffer() else {
            print("[ARTryOnViewModel] No frame available to capture")
            return
        }
        Task {
            let (result, debug) = await analyzer.analyzeWithDebug(frame: frame)
            skinToneResult  = result
            debugFrameInfo  = debug
        }
    }
#endif
}

// MARK: - UIColor Hex initialiser (used for shade hex → Banuba color string)
private extension UIColor {
    convenience init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard hex.count == 6, let int = UInt64(hex, radix: 16) else { return nil }
        let r = CGFloat((int >> 16) & 0xFF) / 255
        let g = CGFloat((int >>  8) & 0xFF) / 255
        let b = CGFloat( int        & 0xFF) / 255
        self.init(red: r, green: g, blue: b, alpha: 1)
    }
}
