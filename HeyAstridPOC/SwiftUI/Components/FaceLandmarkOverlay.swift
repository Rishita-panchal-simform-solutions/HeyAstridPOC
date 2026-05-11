//  FaceLandmarkOverlay.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI
import Vision

// MARK: - Landmark Group
struct LandmarkGroup {
    let points: [CGPoint]   // normalized Vision image-space (y-flipped: 0,0 = bottom-left)
    let color: Color
    let closed: Bool        // whether to close the path (connect last point to first)
}

// MARK: - Face Landmark Detector
class FaceLandmarkDetector: ObservableObject {
    @Published var landmarkGroups: [LandmarkGroup] = []
    @Published var hasFace: Bool = false

    private var lastDetectionTime: Date = .distantPast
    private let minInterval: TimeInterval = 0.25  // detect at most ~4 fps to avoid overload

    /// Call this with a freshly captured UIImage (from CameraManager.capturePhoto)
    func detect(from image: UIImage) {
        let now = Date()
        guard now.timeIntervalSince(lastDetectionTime) >= minInterval else { return }
        lastDetectionTime = now

        guard let cgImage = image.cgImage else { return }

        // Determine the CGImagePropertyOrientation from UIImage orientation
        let orientation = cgImageOrientation(from: image.imageOrientation)

        let request = VNDetectFaceLandmarksRequest { [weak self] req, _ in
            guard let self = self else { return }
            guard let results = req.results as? [VNFaceObservation],
                  let face = results.first else {
                DispatchQueue.main.async { self.hasFace = false; self.landmarkGroups = [] }
                return
            }
            let groups = self.buildGroups(from: face)
            DispatchQueue.main.async {
                self.hasFace = true
                self.landmarkGroups = groups
            }
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        DispatchQueue.global(qos: .userInteractive).async {
            try? handler.perform([request])
        }
    }

    // MARK: - Build colored landmark groups from a VNFaceObservation
    private func buildGroups(from face: VNFaceObservation) -> [LandmarkGroup] {
        guard let lm = face.landmarks else { return [] }
        let bb = face.boundingBox   // normalized image-space, y-flipped

        func convert(_ region: VNFaceLandmarkRegion2D?) -> [CGPoint] {
            guard let region = region else { return [] }
            return region.normalizedPoints.map { pt in
                // pt is normalized to the face bounding box
                CGPoint(
                    x: bb.minX + pt.x * bb.width,
                    y: bb.minY + pt.y * bb.height
                )
            }
        }

        var groups: [LandmarkGroup] = []

        // Face contour
        if let pts = lm.faceContour, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .cyan, closed: false))
        }
        // Left eyebrow
        if let pts = lm.leftEyebrow, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .yellow, closed: false))
        }
        // Right eyebrow
        if let pts = lm.rightEyebrow, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .yellow, closed: false))
        }
        // Left eye
        if let pts = lm.leftEye, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .green, closed: true))
        }
        // Right eye
        if let pts = lm.rightEye, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .green, closed: true))
        }
        // Left pupil
        if let pts = lm.leftPupil, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .mint, closed: true))
        }
        // Right pupil
        if let pts = lm.rightPupil, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .mint, closed: true))
        }
        // Nose crest
        if let pts = lm.noseCrest, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .orange, closed: false))
        }
        // Medial axis (nose bridge)
        if let pts = lm.medianLine, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .orange.opacity(0.6), closed: false))
        }
        // Outer lips
        if let pts = lm.outerLips, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .pink, closed: true))
        }
        // Inner lips
        if let pts = lm.innerLips, pts.pointCount > 0 {
            groups.append(LandmarkGroup(points: convert(pts), color: .red, closed: true))
        }

        return groups
    }

    // MARK: - Orientation helper
    private func cgImageOrientation(from uiOrientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch uiOrientation {
        case .up:            return .up
        case .down:          return .down
        case .left:          return .left
        case .right:         return .right
        case .upMirrored:    return .upMirrored
        case .downMirrored:  return .downMirrored
        case .leftMirrored:  return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default:    return .up
        }
    }
}

// MARK: - Overlay View
struct FaceLandmarkOverlay: View {
    let groups: [LandmarkGroup]
    let imageSize: CGSize

    var body: some View {
        GeometryReader { geo in
            let viewSize = geo.size
            let (scale, offset) = aspectFillTransform(imageSize: imageSize, viewSize: viewSize)

            Canvas { ctx, _ in
                for group in groups {
                    let viewPts = group.points.map { pt -> CGPoint in
                        // pt is in Vision image-space normalized coords, y-flipped
                        let imgX = pt.x * imageSize.width
                        let imgY = (1.0 - pt.y) * imageSize.height  // flip y
                        return CGPoint(
                            x: imgX * scale + offset.x,
                            y: imgY * scale + offset.y
                        )
                    }
                    guard viewPts.count >= 2 else { continue }

                    // Connecting lines
                    var path = Path()
                    path.move(to: viewPts[0])
                    for pt in viewPts.dropFirst() { path.addLine(to: pt) }
                    if group.closed { path.closeSubpath() }
                    ctx.stroke(path, with: .color(group.color.opacity(0.85)), lineWidth: 1.5)

                    // Dots at each landmark
                    for pt in viewPts {
                        let dot = Path(ellipseIn: CGRect(x: pt.x - 3, y: pt.y - 3, width: 6, height: 6))
                        ctx.fill(dot, with: .color(group.color))
                        ctx.stroke(dot, with: .color(.black.opacity(0.4)), lineWidth: 0.5)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func aspectFillTransform(imageSize: CGSize, viewSize: CGSize) -> (CGFloat, CGPoint) {
        guard imageSize.width > 0, imageSize.height > 0 else { return (1, .zero) }
        let scaleX = viewSize.width  / imageSize.width
        let scaleY = viewSize.height / imageSize.height
        let scale  = max(scaleX, scaleY)
        let offsetX = (viewSize.width  - imageSize.width  * scale) / 2
        let offsetY = (viewSize.height - imageSize.height * scale) / 2
        return (scale, CGPoint(x: offsetX, y: offsetY))
    }
}

// MARK: - Legend View
struct LandmarkLegendView: View {
    private let items: [(Color, String)] = [
        (.cyan,   "Contour"),
        (.yellow, "Eyebrows"),
        (.green,  "Eyes"),
        (.mint,   "Pupils"),
        (.orange, "Nose"),
        (.pink,   "Lips"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(items, id: \.1) { color, label in
                HStack(spacing: 6) {
                    Circle().fill(color).frame(width: 8, height: 8)
                    Text(label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.55)))
    }
}