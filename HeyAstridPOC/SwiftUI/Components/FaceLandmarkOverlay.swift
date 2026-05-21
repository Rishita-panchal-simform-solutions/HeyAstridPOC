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

// MARK: - Cheek Region Result
/// Represents a cheek region with polygon points in normalized Vision image-space
struct CheekRegion: Identifiable {
    let id = UUID()
    let side: CheekSide
    let normalizedPoints: [CGPoint]   // normalized Vision coords (y-flipped)
    let centerNormalized: CGPoint     // center point in normalized coords
    
    enum CheekSide: String {
        case left, right
    }
    
    /// Convert normalized points to pixel coordinates for a given image size
    func pixelPoints(for imageSize: CGSize) -> [CGPoint] {
        normalizedPoints.map { pt in
            CGPoint(
                x: pt.x * imageSize.width,
                y: (1.0 - pt.y) * imageSize.height  // flip y for pixel coords
            )
        }
    }
    
    /// Center point in pixel coordinates
    func centerPixel(for imageSize: CGSize) -> CGPoint {
        CGPoint(
            x: centerNormalized.x * imageSize.width,
            y: (1.0 - centerNormalized.y) * imageSize.height
        )
    }
}

// MARK: - Face Landmark Detector
class FaceLandmarkDetector: ObservableObject {
    @Published var landmarkGroups: [LandmarkGroup] = []
    @Published var hasFace: Bool = false
    @Published var cheekRegions: [CheekRegion] = []   // Left and right cheek polygons

    private var lastDetectionTime: Date = .distantPast
    private let minInterval: TimeInterval = 0.9  // slightly under 1s timer to never skip a tick
    
    /// Sequence handler for faster repeated detection
    private let sequenceHandler = VNSequenceRequestHandler()
    
    /// Track if detection is in progress to avoid queuing multiple requests
    private var isDetecting = false

    /// Call this with a freshly captured UIImage (from CameraManager.capturePhoto)
    func detect(from image: UIImage) {
        let now = Date()
        guard now.timeIntervalSince(lastDetectionTime) >= minInterval else { return }
        guard !isDetecting else { return }  // Skip if already detecting
        lastDetectionTime = now
        isDetecting = true

        guard let cgImage = image.cgImage else { 
            isDetecting = false
            return 
        }

        // Determine the CGImagePropertyOrientation from UIImage orientation
        let orientation = cgImageOrientation(from: image.imageOrientation)

        let request = VNDetectFaceLandmarksRequest { [weak self] req, _ in
            guard let self = self else { return }
            defer { self.isDetecting = false }
            
            guard let results = req.results as? [VNFaceObservation],
                  let face = results.first else {
                DispatchQueue.main.async { self.hasFace = false; self.landmarkGroups = []; self.cheekRegions = [] }
                return
            }
            let groups = self.buildGroups(from: face)
            let cheeks = self.buildCheekRegions(from: face)
            DispatchQueue.main.async {
                self.hasFace = true
                self.landmarkGroups = groups
                self.cheekRegions = cheeks
            }
        }

        // Use background queue with utility QoS (lower priority than userInteractive)
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            do {
                try self.sequenceHandler.perform([request], on: cgImage, orientation: orientation)
            } catch {
                // Fallback to standard handler
                let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
                try? handler.perform([request])
            }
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

    // MARK: - Build cheek regions from face landmarks
    /// Computes left/right cheek polygon regions using face contour, eyes, nose, and lips
    /// The cheek area is bounded by:
    ///   - Top: bottom of the eye
    ///   - Bottom: top-outer corner of the lips
    ///   - Inner: nose/nostril area
    ///   - Outer: face contour (jawline)
    private func buildCheekRegions(from face: VNFaceObservation) -> [CheekRegion] {
        guard let lm = face.landmarks else { return [] }
        let bb = face.boundingBox

        func toImageCoords(_ pt: CGPoint) -> CGPoint {
            CGPoint(x: bb.minX + pt.x * bb.width, y: bb.minY + pt.y * bb.height)
        }

        func regionPoints(_ region: VNFaceLandmarkRegion2D?) -> [CGPoint] {
            guard let region = region else { return [] }
            return region.normalizedPoints.map { toImageCoords($0) }
        }

        // Get all required landmarks
        let leftEyePts = regionPoints(lm.leftEye)
        let rightEyePts = regionPoints(lm.rightEye)
        let noseCrestPts = regionPoints(lm.noseCrest)
        let outerLipsPts = regionPoints(lm.outerLips)
        let contourPts = regionPoints(lm.faceContour)

        guard !leftEyePts.isEmpty, !rightEyePts.isEmpty,
              !noseCrestPts.isEmpty, !outerLipsPts.isEmpty,
              contourPts.count >= 10 else {
            return []
        }

        var cheeks: [CheekRegion] = []

        // === LEFT CHEEK (viewer's right, subject's left) ===
        // In Vision coordinates, the left cheek is on the right side of the image
        if let leftCheek = computeCheekPolygon(
            eyePoints: leftEyePts,
            noseCrestPoints: noseCrestPts,
            outerLipsPoints: outerLipsPts,
            contourPoints: contourPts,
            isLeftCheek: true,
            boundingBox: bb
        ) {
            cheeks.append(leftCheek)
        }

        // === RIGHT CHEEK (viewer's left, subject's right) ===
        if let rightCheek = computeCheekPolygon(
            eyePoints: rightEyePts,
            noseCrestPoints: noseCrestPts,
            outerLipsPoints: outerLipsPts,
            contourPoints: contourPts,
            isLeftCheek: false,
            boundingBox: bb
        ) {
            cheeks.append(rightCheek)
        }

        return cheeks
    }

    /// Computes a single cheek polygon
    private func computeCheekPolygon(
        eyePoints: [CGPoint],
        noseCrestPoints: [CGPoint],
        outerLipsPoints: [CGPoint],
        contourPoints: [CGPoint],
        isLeftCheek: Bool,
        boundingBox bb: CGRect
    ) -> CheekRegion? {
        // Find key anchor points
        
        // 1. Eye bottom point (lowest y value since Vision coords are flipped)
        let eyeBottomY = eyePoints.map(\.y).min() ?? 0
        let eyeOuterX = isLeftCheek ? eyePoints.map(\.x).max() ?? 0 : eyePoints.map(\.x).min() ?? 0
        let eyeInnerX = isLeftCheek ? eyePoints.map(\.x).min() ?? 0 : eyePoints.map(\.x).max() ?? 0
        
        // 2. Nose side point - use the nose crest to find the nostril-level width
        let noseBottomY = noseCrestPoints.map(\.y).min() ?? 0
        let noseCenterX = noseCrestPoints.reduce(0.0) { $0 + $1.x } / CGFloat(noseCrestPoints.count)
        
        // 3. Find lips corner (outer corner on the cheek side)
        // Lips points typically go around the mouth; find the extreme x on the cheek side
        let lipCornerX = isLeftCheek ? outerLipsPoints.map(\.x).max() ?? 0 : outerLipsPoints.map(\.x).min() ?? 0
        let lipTopY = outerLipsPoints.map(\.y).max() ?? 0  // top of lips
        
        // 4. Find face contour points for jawline
        // Face contour runs from one side of the jaw to the other
        // Filter contour points on the relevant side
        let cheekContourPts = contourPoints.filter { pt in
            if isLeftCheek {
                return pt.x > noseCenterX
            } else {
                return pt.x < noseCenterX
            }
        }.sorted { $0.y > $1.y } // Sort from top to bottom
        
        guard cheekContourPts.count >= 3 else { return nil }
        
        // Build a polygon for the cheek region
        // We'll create a smooth cheek boundary using key anchor points
        
        // Calculate cheek boundaries
        let cheekTopY = eyeBottomY - (bb.height * 0.05)  // Slightly below eye
        let cheekBottomY = lipTopY + (bb.height * 0.02)  // Just above lips
        
        // Inner boundary (towards nose)
        let innerMargin: CGFloat = bb.width * 0.08
        let cheekInnerX: CGFloat
        if isLeftCheek {
            cheekInnerX = max(lipCornerX + innerMargin, noseCenterX + bb.width * 0.12)
        } else {
            cheekInnerX = min(lipCornerX - innerMargin, noseCenterX - bb.width * 0.12)
        }
        
        // Outer boundary (from face contour)
        // Find contour points in the cheek vertical range
        let cheekRangeContour = cheekContourPts.filter { pt in
            pt.y <= cheekTopY && pt.y >= cheekBottomY
        }
        
        // Build polygon points clockwise
        var polygon: [CGPoint] = []
        
        // Create a curved cheek shape using control points
        // Top inner corner (near eye, towards nose)
        let topInner = CGPoint(x: cheekInnerX, y: cheekTopY)
        polygon.append(topInner)
        
        // Add face contour points for the outer edge (top to bottom)
        let sortedContour = cheekRangeContour.sorted { $0.y > $1.y }
        for pt in sortedContour {
            polygon.append(pt)
        }
        
        // If no contour points in range, use estimated outer boundary
        if sortedContour.isEmpty {
            let outerX = isLeftCheek ? bb.maxX - bb.width * 0.08 : bb.minX + bb.width * 0.08
            polygon.append(CGPoint(x: outerX, y: cheekTopY))
            polygon.append(CGPoint(x: outerX, y: (cheekTopY + cheekBottomY) / 2))
            polygon.append(CGPoint(x: outerX, y: cheekBottomY))
        }
        
        // Bottom inner corner (near mouth, towards nose)
        let bottomInner = CGPoint(x: cheekInnerX, y: cheekBottomY)
        polygon.append(bottomInner)
        
        // Close the polygon smoothly by going back up along inner edge
        // Add intermediate point for smoother curve
        let midY = (cheekTopY + cheekBottomY) / 2
        let midInner = CGPoint(x: cheekInnerX + (isLeftCheek ? -bb.width * 0.02 : bb.width * 0.02), y: midY)
        polygon.append(midInner)
        
        guard polygon.count >= 4 else { return nil }
        
        // Calculate center point
        let centerX = polygon.reduce(0.0) { $0 + $1.x } / CGFloat(polygon.count)
        let centerY = polygon.reduce(0.0) { $0 + $1.y } / CGFloat(polygon.count)
        
        return CheekRegion(
            side: isLeftCheek ? .left : .right,
            normalizedPoints: polygon,
            centerNormalized: CGPoint(x: centerX, y: centerY)
        )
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

// MARK: - Cheek Overlay View
/// Specialized overlay for displaying cheek regions with optional fill and stroke
struct CheekOverlay: View {
    let cheekRegions: [CheekRegion]
    let imageSize: CGSize
    var fillColor: Color = .purple.opacity(0.3)
    var strokeColor: Color = .purple
    var showCenterMarker: Bool = true
    
    var body: some View {
        GeometryReader { geo in
            let viewSize = geo.size
            let (scale, offset) = aspectFillTransform(imageSize: imageSize, viewSize: viewSize)
            
            Canvas { ctx, _ in
                for cheek in cheekRegions {
                    let viewPts = cheek.normalizedPoints.map { pt -> CGPoint in
                        let imgX = pt.x * imageSize.width
                        let imgY = (1.0 - pt.y) * imageSize.height  // flip y
                        return CGPoint(
                            x: imgX * scale + offset.x,
                            y: imgY * scale + offset.y
                        )
                    }
                    guard viewPts.count >= 3 else { continue }
                    
                    // Build closed path for cheek region
                    var path = Path()
                    path.move(to: viewPts[0])
                    for pt in viewPts.dropFirst() {
                        path.addLine(to: pt)
                    }
                    path.closeSubpath()
                    
                    // Fill the cheek region
                    ctx.fill(path, with: .color(fillColor))
                    
                    // Stroke the boundary
                    ctx.stroke(path, with: .color(strokeColor), lineWidth: 2)
                    
                    // Draw center marker
                    if showCenterMarker {
                        let center = cheek.centerNormalized
                        let centerImgX = center.x * imageSize.width
                        let centerImgY = (1.0 - center.y) * imageSize.height
                        let centerView = CGPoint(
                            x: centerImgX * scale + offset.x,
                            y: centerImgY * scale + offset.y
                        )
                        
                        // Crosshair at center
                        let crossSize: CGFloat = 8
                        var hLine = Path()
                        hLine.move(to: CGPoint(x: centerView.x - crossSize, y: centerView.y))
                        hLine.addLine(to: CGPoint(x: centerView.x + crossSize, y: centerView.y))
                        
                        var vLine = Path()
                        vLine.move(to: CGPoint(x: centerView.x, y: centerView.y - crossSize))
                        vLine.addLine(to: CGPoint(x: centerView.x, y: centerView.y + crossSize))
                        
                        ctx.stroke(hLine, with: .color(.white), lineWidth: 2)
                        ctx.stroke(vLine, with: .color(.white), lineWidth: 2)
                        
                        // Center dot
                        let dot = Path(ellipseIn: CGRect(
                            x: centerView.x - 4,
                            y: centerView.y - 4,
                            width: 8,
                            height: 8
                        ))
                        ctx.fill(dot, with: .color(strokeColor))
                        ctx.stroke(dot, with: .color(.white), lineWidth: 1)
                    }
                    
                    // Draw label for cheek side
                    let labelPt = viewPts.first ?? .zero
                    let labelText = cheek.side == .left ? "L" : "R"
                    ctx.draw(
                        Text(labelText)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white),
                        at: CGPoint(x: labelPt.x + 10, y: labelPt.y - 10)
                    )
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