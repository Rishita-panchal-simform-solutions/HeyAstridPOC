import SwiftUI
import BNBSdkApi
import BNBSdkCore
import Combine
import Vision

// MARK: - Skin Tone Category
struct SkinToneCategory {
    let name: String
    let range: ClosedRange<Int>
    let description: String
}

// MARK: - Skin Tone Result
struct SkinToneResultModel: Identifiable {
    let id = UUID()
    let color: Color
    let uiColor: UIColor
    let hexCode: String
    let timestamp: Date
    
    init(uiColor: UIColor) {
        self.uiColor = uiColor
        self.color = Color(uiColor)
        
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.hexCode = String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
        self.timestamp = Date()
    }
}

// MARK: - Skin Tone View Model
class SkinToneViewModel: ObservableObject {
    @Published var skinToneName = "Analyzing…"
    @Published var skinTypeDescription = "Position your face in the frame"
    @Published var hexCode = "#------"
    @Published var detectedColor: Color = .gray
    @Published var isDetecting = false
    @Published var history: [SkinToneResultModel] = []
    @Published var detectedGender: BNBGender = .undefined

    // Face landmark detection
    let landmarkDetector = FaceLandmarkDetector()
    @Published var capturedImageSize: CGSize = CGSize(width: 720, height: 1280)

    let cameraManager: CameraManager
    private var detectionTimer: Timer?
    private var landmarkTimer: Timer?
    private var lastDetectionTime: Date?
    private var cancellables = Set<AnyCancellable>()

    private let categories: [SkinToneCategory] = [
        SkinToneCategory(name: "Very Fair",  range: 0...15,   description: "Type I - Very light, always burns"),
        SkinToneCategory(name: "Fair",       range: 16...30,  description: "Type II - Light, burns easily"),
        SkinToneCategory(name: "Light",      range: 31...45,  description: "Type III - Light-medium, sometimes burns"),
        SkinToneCategory(name: "Medium",     range: 46...60,  description: "Type IV - Medium, rarely burns"),
        SkinToneCategory(name: "Tan",        range: 61...75,  description: "Type V - Medium-dark, very rarely burns"),
        SkinToneCategory(name: "Dark",       range: 76...90,  description: "Type VI - Dark, never burns"),
        SkinToneCategory(name: "Very Dark",  range: 91...100, description: "Type VI+ - Very dark skin")
    ]

    var genderString: String {
        switch detectedGender {
        case .male:      return "Male"
        case .female:    return "Female"
        case .undefined: return "Unknown"
        @unknown default: return "Unknown"
        }
    }

    var genderIcon: String {
        switch detectedGender {
        case .male:      return "person.fill"
        case .female:    return "person.fill"
        case .undefined: return "questionmark.circle"
        @unknown default: return "questionmark.circle"
        }
    }

    init() {
        cameraManager = CameraManager(cameraMode: .FrontCameraSession)
        startAutoDetection()
        startLandmarkDetection()
        // Forward gender updates from BNBFaceTracker → ViewModel
        cameraManager.$detectedGender
            .receive(on: DispatchQueue.main)
            .assign(to: &$detectedGender)
    }

    private func startAutoDetection() {
        detectionTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            guard let self = self, !self.isDetecting else { return }
            self.runDetection()
        }
    }

    /// Capture frames at ~3 fps solely for landmark detection overlay
    private func startLandmarkDetection() {
        landmarkTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            // Snapshot the rendered view so landmarks map to the same frame as displayed
            guard let image = self.cameraManager.snapshotRenderedFrame() else { return }
            self.capturedImageSize = image.size
            self.landmarkDetector.detect(from: image)
        }
    }

    private func runDetection() {
        isDetecting = true
        // Use a rendered snapshot of the EffectPlayerView so the sampled colour
        // matches exactly what Banuba displays on screen (same color pipeline).
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let image = self.cameraManager.snapshotRenderedFrame() else {
                self.isDetecting = false
                return
            }
            DispatchQueue.main.async {
                self.capturedImageSize = image.size
            }
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else { return }
                self.analyzeSkinTone(from: image)
                DispatchQueue.main.async { self.isDetecting = false }
            }
        }
    }
    
    private func analyzeSkinTone(from image: UIImage) {
        guard let cgImage = image.cgImage else { return }

        // Try contour-masked sampling first, fall back to center-crop
        let contourPts = extractFaceContourPoints(from: cgImage,
                                                  orientation: cgImageOrientation(from: image.imageOrientation))
        let skinColor: UIColor?
        if let pts = contourPts {
            skinColor = extractSkinColorInsideContour(from: cgImage, contourPixelPoints: pts)
        } else {
            skinColor = extractSkinColor(from: cgImage)
        }

        if let skinColor = skinColor {
            let result = SkinToneResultModel(uiColor: skinColor)

            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            skinColor.getRed(&r, green: &g, blue: &b, alpha: &a)
            let luminance = 0.299 * r + 0.587 * g + 0.114 * b
            let skinToneIndex = Int((1 - luminance) * 100)

            var name = "Unknown"
            var desc = ""
            for category in categories {
                if category.range.contains(skinToneIndex) {
                    name = category.name
                    desc = category.description
                    break
                }
            }

            DispatchQueue.main.async {
                self.detectedColor = result.color
                self.hexCode = result.hexCode
                self.skinToneName = name
                self.skinTypeDescription = desc
                self.history.append(result)
                if self.history.count > 5 { self.history.removeFirst() }
            }
        } else {
            DispatchQueue.main.async {
                self.skinToneName = "No face detected"
                self.skinTypeDescription = "Please position your face in the frame"
            }
        }
    }
    
    // MARK: - Contour-based skin color extraction

    /// Runs VNDetectFaceLandmarksRequest synchronously and returns faceContour points
    /// converted to cgImage pixel space (y-down).
    private func extractFaceContourPoints(from cgImage: CGImage,
                                          orientation: CGImagePropertyOrientation) -> [CGPoint]? {
        var contourPoints: [CGPoint]? = nil
        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        try? handler.perform([request])
        guard let results = request.results as? [VNFaceObservation],
              let face = results.first,
              let contour = face.landmarks?.faceContour,
              contour.pointCount > 0 else { return nil }

        let bb = face.boundingBox
        let w = CGFloat(cgImage.width)
        let h = CGFloat(cgImage.height)

        contourPoints = contour.normalizedPoints.map { pt in
            // pt is normalized within the bounding box; Vision y is bottom-left
            let imgX = (bb.minX + pt.x * bb.width)  * w
            let imgY = (1.0 - (bb.minY + pt.y * bb.height)) * h  // flip y to top-left
            return CGPoint(x: imgX, y: imgY)
        }
        return contourPoints
    }

    /// Sample only pixels whose (x,y) falls inside the face contour polygon.
    private func extractSkinColorInsideContour(from cgImage: CGImage,
                                               contourPixelPoints: [CGPoint]) -> UIColor? {
        guard contourPixelPoints.count >= 3 else { return nil }

        let minX = Int(max(0, contourPixelPoints.map(\.x).min()! - 1))
        let minY = Int(max(0, contourPixelPoints.map(\.y).min()! - 1))
        let maxX = Int(min(CGFloat(cgImage.width  - 1), contourPixelPoints.map(\.x).max()! + 1))
        let maxY = Int(min(CGFloat(cgImage.height - 1), contourPixelPoints.map(\.y).max()! + 1))

        guard let dataProvider = cgImage.dataProvider,
              let data = dataProvider.data,
              let bytes = CFDataGetBytePtr(data) else { return nil }

        let bytesPerPixel = cgImage.bitsPerPixel / 8
        let bytesPerRow   = cgImage.bytesPerRow

        // Detect whether the image is BGRA or RGBA so we read channels correctly
        let bitmapInfo  = cgImage.bitmapInfo
        let byteOrder   = bitmapInfo.intersection(.byteOrderMask)
        let isBGRA      = (byteOrder == .byteOrder32Little)   // BGRA on little-endian iOS
        let rIdx = isBGRA ? 2 : 0
        let gIdx = 1
        let bIdx = isBGRA ? 0 : 2

        var totalR: CGFloat = 0, totalG: CGFloat = 0, totalB: CGFloat = 0, count: CGFloat = 0

        for y in stride(from: minY, to: maxY, by: 3) {
            for x in stride(from: minX, to: maxX, by: 3) {
                guard pointInsidePolygon(CGPoint(x: x, y: y), polygon: contourPixelPoints) else { continue }
                let offset = y * bytesPerRow + x * bytesPerPixel
                let r = CGFloat(bytes[offset + rIdx]) / 255.0
                let g = CGFloat(bytes[offset + gIdx]) / 255.0
                let b = CGFloat(bytes[offset + bIdx]) / 255.0
                let brightness = 0.299 * r + 0.587 * g + 0.114 * b
                guard brightness > 0.08 && brightness < 0.97 else { continue }
                // Linearise sRGB before averaging to avoid gamma-darkening
                totalR += sRGBToLinear(r); totalG += sRGBToLinear(g); totalB += sRGBToLinear(b)
                count += 1
            }
        }
        guard count > 30 else { return nil }
        // Re-encode averaged linear values back to sRGB for display
        return UIColor(
            red:   linearToSRGB(totalR / count),
            green: linearToSRGB(totalG / count),
            blue:  linearToSRGB(totalB / count),
            alpha: 1.0
        )
    }

    // sRGB ↔ linear conversion (IEC 61966-2-1)
    private func sRGBToLinear(_ c: CGFloat) -> CGFloat {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    private func linearToSRGB(_ c: CGFloat) -> CGFloat {
        c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1.0 / 2.4) - 0.055
    }

    /// Ray-casting point-in-polygon test.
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

    // MARK: - Fallback: center-crop skin color extraction
    private func extractSkinColor(from cgImage: CGImage) -> UIColor? {
        let width = cgImage.width
        let height = cgImage.height
        
        let centerX = width / 2
        let centerY = height / 2
        let sampleSize = min(width, height) / 4
        
        let startX = max(0, centerX - sampleSize / 2)
        let startY = max(0, centerY - sampleSize / 2)
        let endX = min(width, centerX + sampleSize / 2)
        let endY = min(height, centerY + sampleSize / 2)
        
        guard let dataProvider = cgImage.dataProvider,
              let data = dataProvider.data,
              let bytes = CFDataGetBytePtr(data) else {
            return nil
        }
        
        let bytesPerPixel = cgImage.bitsPerPixel / 8
        let bytesPerRow = cgImage.bytesPerRow

        let bitmapInfo = cgImage.bitmapInfo
        let byteOrder  = bitmapInfo.intersection(.byteOrderMask)
        let isBGRA     = (byteOrder == .byteOrder32Little)
        let rIdx = isBGRA ? 2 : 0
        let gIdx = 1
        let bIdx = isBGRA ? 0 : 2
        
        var totalR: CGFloat = 0
        var totalG: CGFloat = 0
        var totalB: CGFloat = 0
        var sampleCount: CGFloat = 0
        
        for y in stride(from: startY, to: endY, by: 4) {
            for x in stride(from: startX, to: endX, by: 4) {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let r = CGFloat(bytes[offset + rIdx]) / 255.0
                let g = CGFloat(bytes[offset + gIdx]) / 255.0
                let b = CGFloat(bytes[offset + bIdx]) / 255.0
                if isSkinColor(r: r, g: g, b: b) {
                    totalR += r
                    totalG += g
                    totalB += b
                    sampleCount += 1
                }
            }
        }
        
        guard sampleCount > 100 else { return nil }
        
        return UIColor(
            red: totalR / sampleCount,
            green: totalG / sampleCount,
            blue: totalB / sampleCount,
            alpha: 1.0
        )
    }
    
    private func isSkinColor(r: CGFloat, g: CGFloat, b: CGFloat) -> Bool {
        let isRGBOrdered = r > g && g > b
        let hasMinBrightness = r > 0.2 && g > 0.1 && b > 0.05
        let hasMaxBrightness = r < 0.95 && g < 0.9 && b < 0.85
        let ratioCheck = (r - g) < 0.3 && (g - b) < 0.3
        
        let maxVal = max(r, g, b)
        let minVal = min(r, g, b)
        let saturation = maxVal > 0 ? (maxVal - minVal) / maxVal : 0
        let notTooSaturated = saturation < 0.5
        
        return (isRGBOrdered || (r > b && g > b)) && hasMinBrightness && hasMaxBrightness && ratioCheck && notTooSaturated
    }
    
    func rotateCamera() {
        cameraManager.switchCamera()
    }

    func reset() {
        history.removeAll()
        detectedColor = .gray
        skinToneName = "Analyzing…"
        skinTypeDescription = "Position your face in the frame"
        hexCode = "#------"
    }

    func cleanup() {
        detectionTimer?.invalidate()
        detectionTimer = nil
        landmarkTimer?.invalidate()
        landmarkTimer = nil
        cameraManager.stop()
    }
}

// MARK: - Skin Tone View
struct SkinToneView: View {
    @StateObject private var viewModel = SkinToneViewModel()
    @State private var showLandmarks: Bool = true

    var body: some View {
        ZStack {
            // Camera feed (full screen)
            CameraView(cameraManager: viewModel.cameraManager, effectName: "SkinTone", enableFaceDetection: true)
                .ignoresSafeArea()

            // Face landmark overlay
            if showLandmarks {
                FaceLandmarkOverlay(
                    groups: viewModel.landmarkDetector.landmarkGroups,
                    imageSize: viewModel.capturedImageSize
                )
                .ignoresSafeArea()

                // No landmarks banner
                if !viewModel.landmarkDetector.hasFace {
                    VStack {
                        Spacer()
                        HStack(spacing: 8) {
                            Image(systemName: "face.dashed")
                                .font(.system(size: 15, weight: .semibold))
                            Text("No landmarks found")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Color.black.opacity(0.6)))
                        .padding(.bottom, 200)
                    }
                    .transition(.opacity.animation(.easeInOut(duration: 0.3)))
                }
            }

            // Top controls: landmark toggle + legend
            VStack {
                HStack(alignment: .top) {
                    // Landmark toggle button
                    Button {
                        showLandmarks.toggle()
                    } label: {
                        Label(
                            showLandmarks ? "Hide Landmarks" : "Show Landmarks",
                            systemImage: showLandmarks ? "eye.slash.fill" : "eye.fill"
                        )
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                    }

                    Spacer()

                    // Legend (only when landmarks are visible)
                    if showLandmarks {
                        LandmarkLegendView()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Spacer()
            }

            // Bottom result panel — hidden when no face is detected
            VStack {
                Spacer()

                VStack(spacing: 12) {
                    // Colour swatch
                    ZStack {
                        Circle()
                            .fill(viewModel.detectedColor)
                            .frame(width: 70, height: 70)
                            .overlay(Circle().stroke(Color.white, lineWidth: 3))

                        if viewModel.isDetecting {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .scaleEffect(1.3)
                        }
                    }

                    Text(viewModel.skinToneName)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)

                    // Gender badge from Banuba SDK
                    HStack(spacing: 6) {
                        Image(systemName: viewModel.genderIcon)
                            .font(.system(size: 13, weight: .semibold))
                        Text("Gender: \(viewModel.genderString)")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.white.opacity(0.15)))
                    .foregroundColor(.white)

                    Text(viewModel.hexCode)
                        .font(.system(size: 15, weight: .medium, design: .monospaced))
                        .foregroundColor(.white.opacity(0.85))

                    Text(viewModel.skinTypeDescription)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    // History strip
                    if !viewModel.history.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(viewModel.history) { result in
                                Circle()
                                    .fill(result.color)
                                    .frame(width: 28, height: 28)
                                    .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            }
                        }
                    }

                    // Rotate / Reset
                    HStack(spacing: 24) {
                        ActionButton(icon: "camera.rotate.fill") { viewModel.rotateCamera() }
                        ActionButton(icon: "arrow.clockwise")    { viewModel.reset() }
                    }
                    .padding(.top, 4)
                }
                .padding(.vertical, 16)
                .padding(.horizontal, 20)
                .background(
                    LinearGradient(
                        colors: [.black.opacity(0), .black.opacity(0.78), .black.opacity(0.93)],
                        startPoint: .top, endPoint: .bottom
                    )
                    .ignoresSafeArea(edges: .bottom)
                )
            }
            .opacity(viewModel.landmarkDetector.hasFace ? 1 : 0)
            .animation(.easeInOut(duration: 0.35), value: viewModel.landmarkDetector.hasFace)
        }
        .ignoresSafeArea(edges: .bottom)
        .navigationTitle("Skin Tone Detection")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { viewModel.cleanup() }
    }
}

#Preview {
    NavigationStack {
        SkinToneView()
    }
}
