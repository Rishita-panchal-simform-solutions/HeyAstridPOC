import Foundation
import CoreVideo

// TODO: Replace with Core ML model

/// A mock skin-tone analyser that accepts a camera frame but ignores it for now.
/// When Core ML is ready, replace the body of `analyze(frame:)` — the signature stays the same.
final class DummySkinToneAnalyzer {

    // Possible results to cycle through for demo purposes
    private static let mockResults: [SkinToneResult] = [
        SkinToneResult(
            fitzpatrickType: "IV",
            undertone: "warm",
            confidence: 0.91,
            itaAngle: 28.5
        ),
        SkinToneResult(
            fitzpatrickType: "V",
            undertone: "neutral",
            confidence: 0.87,
            itaAngle: 18.2
        ),
        SkinToneResult(
            fitzpatrickType: "VI",
            undertone: "cool",
            confidence: 0.83,
            itaAngle: 8.7
        )
    ]

    /// Simulates ML inference with a 1-second delay.
    /// - Parameter frame: The latest `CVPixelBuffer` from the front camera.
    ///   Currently unused — real Core ML will run the model on this buffer.
    /// - Returns: A `SkinToneResult` (currently hardcoded; will be model output).
    func analyze(frame: CVPixelBuffer?) async -> SkinToneResult {
        // Simulate ML processing time
        try? await Task.sleep(nanoseconds: 1_000_000_000)

        // TODO: Replace with Core ML model — example:
        // guard let frame else { return Self.mockResults[0] }
        // let model = try! SkinToneClassifier(configuration: MLModelConfiguration())
        // let output = try! model.prediction(image: frame)
        // return SkinToneResult(from: output)

        let index = Int.random(in: 0..<Self.mockResults.count)
        return Self.mockResults[index]
    }
}
