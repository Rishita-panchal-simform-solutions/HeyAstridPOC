import Foundation
import Combine
import Vision

@MainActor
final class ARTryOnViewModel: ObservableObject {

    // MARK: - Published State

    @Published private(set) var sessionState: ARSessionState = .idle
    @Published private(set) var recommendedShades: [ShadeRecommendation] = []
    @Published var activeShade: ShadeRecommendation?
    @Published private(set) var skinToneResult: SkinToneResult?

    // MARK: - Dependencies

    private let analyzer = DummySkinToneAnalyzer()
    private let shadeService = MockShadeService()

    /// Injected so the ViewModel can pull the latest camera frame when analysis starts.
    weak var cameraManager: CameraSessionManager?

    // MARK: - Session Lifecycle

    func startSession() {
        guard sessionState == .idle || {
            if case .error = sessionState { return true }
            return false
        }() else { return }

        Task {
            // Step 1 – wait until a frame containing a face is detected
            sessionState = .analyzing(message: "Looking for face…")

            guard let faceBuffer = await waitForFaceFrame() else {
                sessionState = .error("No face detected. Please face the camera.")
                return
            }

            // Step 2 – analyse skin tone using confirmed face frame
            sessionState = .analyzing(message: "Analysing skin tone…")
            let toneResult = await analyzer.analyze(frame: faceBuffer)
            skinToneResult = toneResult

            // Step 3 – fetch shade recommendations
            sessionState = .analyzing(message: "Finding shades…")
            let shades = await shadeService.fetchShades(for: toneResult)
            recommendedShades = shades
            activeShade = shades.first

            sessionState = .ready
        }
    }

    func switchShade(to shade: ShadeRecommendation) {
        activeShade = shade
    }

    func resetSession() {
        sessionState = .idle
        recommendedShades = []
        activeShade = nil
        skinToneResult = nil
    }

    // MARK: - Face Detection

    /// Polls camera frames every 0.2 s until a face is detected or 10 s timeout.
    /// - Returns: The first `CVPixelBuffer` that contains a face, or `nil` on timeout.
    private func waitForFaceFrame() async -> CVPixelBuffer? {
        let maxAttempts = 50          // 50 × 0.2 s = 10 s timeout
        let pollInterval: UInt64 = 200_000_000  // 0.2 s in nanoseconds

        for attempt in 0..<maxAttempts {
            // Animate the dots on the status message every 2 attempts (~0.4 s)
            if attempt % 2 == 0 {
                let dots = String(repeating: ".", count: (attempt / 2) % 4)
                sessionState = .analyzing(message: "Looking for face\(dots)")
            }

            if let buffer = cameraManager?.frameDelegate.latestPixelBuffer {
                let faceFound = await detectFace(in: buffer)
                if faceFound {
                    return buffer   // ← face confirmed; proceed with this frame
                }
            }

            try? await Task.sleep(nanoseconds: pollInterval)
        }

        return nil  // timed out without detecting a face
    }

    /// Uses Vision's `VNDetectFaceRectanglesRequest` to check for a face in the buffer.
    private func detectFace(in pixelBuffer: CVPixelBuffer) async -> Bool {
        await withCheckedContinuation { continuation in
            let request = VNDetectFaceRectanglesRequest { request, error in
                guard error == nil,
                      let results = request.results as? [VNFaceObservation],
                      !results.isEmpty else {
                    continuation.resume(returning: false)
                    return
                }
                // Require at least one detection with confidence > 0.7
                let hasConfidentFace = results.contains { $0.confidence > 0.7 }
                continuation.resume(returning: hasConfidentFace)
            }

            let handler = VNImageRequestHandler(
                cvPixelBuffer: pixelBuffer,
                orientation: .leftMirrored,   // front camera is horizontally flipped
                options: [:]
            )
            try? handler.perform([request])
        }
    }
}
