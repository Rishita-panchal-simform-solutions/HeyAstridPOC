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
    
    // MARK: - Face Landmark Detection (Cheek Regions)
    
    /// Face landmark detector for cheek region detection
    let landmarkDetector = FaceLandmarkDetector()
    
    /// Current captured image size for coordinate transformation
    @Published var capturedImageSize: CGSize = CGSize(width: 720, height: 1280)
    
    /// Whether to show cheek overlays on the camera feed (disabled by default for performance)
    @Published var showCheekOverlay: Bool = false
    
    /// Timer for continuous landmark detection
    private var landmarkTimer: Timer?
    
    /// Cached color space for pixel buffer creation (avoid allocation per frame)
    private let deviceRGBColorSpace = CGColorSpaceCreateDeviceRGB()
    
    /// Cached pixel buffer for reuse (avoid allocation per frame)
    private var cachedPixelBuffer: CVPixelBuffer?
    private var cachedBufferSize: (width: Int, height: Int) = (0, 0)
    /// Guard against overlapping landmark detection calls
    private var isCapturingLandmarkFrame = false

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

            // Poll up to 2 seconds for Banuba to produce a rendered frame
            var frame = snapshotPixelBuffer()
            var attempts = 0
            while frame == nil && attempts < 20 {
                try? await Task.sleep(nanoseconds: 100_000_000)  // 0.1s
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
        stopLandmarkDetection()
        sessionState = .idle
        recommendedShades = []
        activeShade = nil
        recommendedLipstickShades = []
        activeLipstickShade = nil
        skinToneResult = nil
    }
    
    // MARK: - Cheek Landmark Detection
    
    /// Starts continuous landmark detection at ~1 fps for cheek overlay
    func startLandmarkDetection() {
        guard landmarkTimer == nil else { return }
        landmarkTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, !self.isCapturingLandmarkFrame else { return }
            self.isCapturingLandmarkFrame = true
            // Capture snapshot on main thread (required), then detect on background
            let image = self.cameraManager?.snapshotRenderedFrame()
            Task { @MainActor in
                defer { self.isCapturingLandmarkFrame = false }
                guard let image = image else { return }
                self.capturedImageSize = image.size
                self.landmarkDetector.detect(from: image)
            }
        }
        print("[ARTryOnViewModel] 📍 Started cheek landmark detection")
    }
    
    /// Stops continuous landmark detection
    func stopLandmarkDetection() {
        landmarkTimer?.invalidate()
        landmarkTimer = nil
        print("[ARTryOnViewModel] 🛑 Stopped cheek landmark detection")
    }
    
    /// Returns the current cheek regions detected from facial landmarks
    /// Use this to get cheek coordinates for further processing (e.g., color sampling, masking)
    var cheekRegions: [CheekRegion] {
        landmarkDetector.cheekRegions
    }
    
    /// Checks if cheeks are currently detected
    var hasCheeksDetected: Bool {
        !landmarkDetector.cheekRegions.isEmpty && landmarkDetector.hasFace
    }
    
    /// Returns cheek polygon points in pixel coordinates for the given cheek side
    /// - Parameters:
    ///   - side: `.left` or `.right`
    ///   - imageSize: The image size to convert to pixel coordinates (defaults to captured image size)
    /// - Returns: Array of CGPoints forming the cheek polygon in pixel coordinates, or nil if not detected
    func cheekPixelPoints(for side: CheekRegion.CheekSide, imageSize: CGSize? = nil) -> [CGPoint]? {
        let size = imageSize ?? capturedImageSize
        return landmarkDetector.cheekRegions
            .first { $0.side == side }?
            .pixelPoints(for: size)
    }
    
    /// Returns the center point of a cheek in pixel coordinates
    /// - Parameters:
    ///   - side: `.left` or `.right`
    ///   - imageSize: The image size to convert to pixel coordinates (defaults to captured image size)
    /// - Returns: Center point in pixel coordinates, or nil if not detected
    func cheekCenter(for side: CheekRegion.CheekSide, imageSize: CGSize? = nil) -> CGPoint? {
        let size = imageSize ?? capturedImageSize
        return landmarkDetector.cheekRegions
            .first { $0.side == side }?
            .centerPixel(for: size)
    }
    
    /// Returns all cheek regions with their pixel coordinates for a given image size
    /// Useful for batch processing both cheeks
    func allCheekPixelData(for imageSize: CGSize? = nil) -> [(side: CheekRegion.CheekSide, points: [CGPoint], center: CGPoint)] {
        let size = imageSize ?? capturedImageSize
        return landmarkDetector.cheekRegions.map { region in
            (
                side: region.side,
                points: region.pixelPoints(for: size),
                center: region.centerPixel(for: size)
            )
        }
    }
    
    /// Checks if a point falls inside any cheek region
    /// - Parameter point: Point in normalized Vision coordinates (0-1, y-flipped)
    /// - Returns: The cheek side the point is in, or nil if outside all cheeks
    func cheekContaining(normalizedPoint point: CGPoint) -> CheekRegion.CheekSide? {
        for region in landmarkDetector.cheekRegions {
            if pointInsidePolygon(point, polygon: region.normalizedPoints) {
                return region.side
            }
        }
        return nil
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

    // MARK: - Frame Capture (Banuba snapshot → CVPixelBuffer)

    /// Captures a small (224×224) frame as CVPixelBuffer for fast skin analysis.
    private func snapshotPixelBuffer() -> CVPixelBuffer? {
        guard let image = cameraManager?.snapshotForAnalysis(),
              let cgImage = image.cgImage else { return nil }

        let width  = cgImage.width
        let height = cgImage.height
        
        // Reuse cached pixel buffer if dimensions match
        var pixelBuffer: CVPixelBuffer
        if let cached = cachedPixelBuffer,
           cachedBufferSize.width == width,
           cachedBufferSize.height == height {
            pixelBuffer = cached
        } else {
            // Create new buffer and cache it
            let attrs: [CFString: Any] = [
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true,
                kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
            ]
            var pb: CVPixelBuffer?
            guard CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                                      kCVPixelFormatType_32ARGB,
                                      attrs as CFDictionary, &pb) == kCVReturnSuccess,
                  let newBuffer = pb else { return nil }
            cachedPixelBuffer = newBuffer
            cachedBufferSize = (width, height)
            pixelBuffer = newBuffer
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: width, height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: deviceRGBColorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        )
        ctx?.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        return pixelBuffer
    }

#if DEBUG
    /// Prevents overlapping live-debug refreshes
    private var isLiveDebugRefreshing = false

    /// Lightweight refresh for the live debug overlay — skipped if already in progress.
    func refreshForLiveDebug() {
        guard !isLiveDebugRefreshing else { return }
        isLiveDebugRefreshing = true
        captureCurrentFrame()
        // Reset flag after enough time for analyzeWithDebug to finish
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.isLiveDebugRefreshing = false
        }
    }

    func captureCurrentFrame() {
        // Use full-resolution snapshot for debug display so the frame looks correct
        guard let fullImage = cameraManager?.snapshotRenderedFrame(),
              let cgImage = fullImage.cgImage else {
            print("[ARTryOnViewModel] No frame available to capture")
            return
        }

        // Convert full-res UIImage → CVPixelBuffer for analyzeWithDebug
        let width  = cgImage.width
        let height = cgImage.height
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]
        var pb: CVPixelBuffer?
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                                  kCVPixelFormatType_32ARGB,
                                  attrs as CFDictionary, &pb) == kCVReturnSuccess,
              let frame = pb else { return }
        CVPixelBufferLockBaseAddress(frame, [])
        let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(frame),
            width: width, height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(frame),
            space: deviceRGBColorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        )
        ctx?.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        CVPixelBufferUnlockBaseAddress(frame, [])

        let leftCheekNormalized = landmarkDetector.cheekRegions
            .first { $0.side == .left }?.normalizedPoints
        let rightCheekNormalized = landmarkDetector.cheekRegions
            .first { $0.side == .right }?.normalizedPoints
        let cheekPolygonsNormalized = (left: leftCheekNormalized, right: rightCheekNormalized)

        Task { @MainActor in
            let (result, debug) = await analyzer.analyzeWithDebug(
                frame: frame,
                cheekPolygonsNormalized: cheekPolygonsNormalized
            )
            self.skinToneResult = result
            self.debugFrameInfo = debug
            self.objectWillChange.send()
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
