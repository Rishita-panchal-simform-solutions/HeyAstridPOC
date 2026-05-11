//  DebugFrameInfo.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import Foundation
import UIKit

#if DEBUG
/// Carries all intermediate values produced while analysing one camera frame.
/// Used to render the `FramePreviewView` debug sheet.
struct DebugFrameInfo {
    let frameImage: UIImage          // the raw camera frame as a UIImage
    let cheekImage: UIImage?         // cropped cheek region (optional visualisation)

    // Color values at each stage
    let rgbR: Int                    // 0–255
    let rgbG: Int
    let rgbB: Int
    let labL: Float
    let labA: Float
    let labB: Float
    let itaDegrees: Float

    // ML result
    let mlLabel: String              // e.g "IV_warm"
    let fitzpatrickType: String      // e.g "IV"
    let undertone: String            // e.g "warm"
    let confidence: Float            // 0–1

    // Convenience display strings
    var rgbString: String  { "R:\(rgbR)  G:\(rgbG)  B:\(rgbB)" }
    var labString: String  { "L:\(String(format:"%.1f",labL))  a:\(String(format:"%.1f",labA))  b:\(String(format:"%.1f",labB))" }
    var itaString: String  { "\(String(format:"%.1f",itaDegrees))°" }
    var confidenceString: String { "\(Int(confidence * 100))%" }
}
#endif
