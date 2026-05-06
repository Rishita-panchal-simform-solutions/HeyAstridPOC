import Foundation
import Combine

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

    /// Starts the analysis pipeline: grabs the latest camera frame, analyses skin tone,
    /// then fetches shade recommendations.
    func startSession() {
        guard sessionState == .idle || {
            if case .error = sessionState { return true }
            return false
        }() else { return }

        Task {
            // Step 1 – grab the latest frame from the camera
            let frame = cameraManager?.frameDelegate.latestPixelBuffer

            // Step 2 – analyse skin tone (passes frame; dummy ignores it for now)
            sessionState = .analyzing(message: "Analysing skin tone…")
            let toneResult = await analyzer.analyze(frame: frame)
            skinToneResult = toneResult

            // Step 3 – fetch shade recommendations
            sessionState = .analyzing(message: "Finding shades…")
            let shades = await shadeService.fetchShades(for: toneResult)
            recommendedShades = shades
            activeShade = shades.first

            sessionState = .ready
        }
    }

    /// Switches the active shade without restarting the camera or re-running analysis.
    func switchShade(to shade: ShadeRecommendation) {
        activeShade = shade
    }

    /// Resets the session so the user can re-analyse.
    func resetSession() {
        sessionState = .idle
        recommendedShades = []
        activeShade = nil
        skinToneResult = nil
    }
}
