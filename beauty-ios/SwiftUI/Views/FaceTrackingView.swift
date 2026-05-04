import SwiftUI
import BNBSdkApi
import BNBSdkCore

// MARK: - Face Tracking View Model
class FaceTrackingViewModel: ObservableObject {
    @Published var trackingData = FaceTrackingData()
    @Published var skinToneName = "—"
    @Published var skinToneHex = "#------"
    @Published var skinToneColor: Color = .gray
    @Published var skinTypeDescription = ""
    @Published var isAnalyzingSkin = false
    @Published var showLandmarks = true
    @Published var selectedTab: TrackingTab = .overview
    
    var cameraManager: CameraManager
    
    let skinCategories: [(name: String, range: ClosedRange<Int>, desc: String)] = [
        ("Very Fair", 0...15, "Type I — Very light, always burns"),
        ("Fair", 16...30, "Type II — Light, burns easily"),
        ("Light", 31...45, "Type III — Light-medium, sometimes burns"),
        ("Medium", 46...60, "Type IV — Medium, rarely burns"),
        ("Tan", 61...75, "Type V — Medium-dark, very rarely burns"),
        ("Dark", 76...90, "Type VI — Dark, never burns"),
        ("Very Dark", 91...100, "Type VI+ — Very dark skin"),
    ]
    
    enum TrackingTab: String, CaseIterable {
        case overview = "Overview"
        case landmarks = "Landmarks"
        case expressions = "Expressions"
        case skinTone = "Skin Tone"
    }
    
    init() {
        cameraManager = CameraManager(cameraMode: .FrontCameraSession)
    }
    
    func update() {
        trackingData = cameraManager.faceTrackingData
    }
    
    // MARK: - Gender
    var genderString: String {
        switch trackingData.gender {
        case .male: return "Male"
        case .female: return "Female"
        case .undefined: return "Unknown"
        @unknown default: return "Unknown"
        }
    }
    
    var genderIcon: String {
        switch trackingData.gender {
        case .male: return "figure.stand"
        case .female: return "figure.stand.dress"
        case .undefined: return "questionmark.circle"
        @unknown default: return "questionmark.circle"
        }
    }
    
    // MARK: - Head rotation description
    var headPoseDescription: String {
        let pitch = trackingData.headRotationX
        let yaw = trackingData.headRotationY
        let roll = trackingData.headRotationZ
        
        var parts: [String] = []
        if abs(pitch) > 10 { parts.append(pitch > 0 ? "Looking Up" : "Looking Down") }
        if abs(yaw) > 10 { parts.append(yaw > 0 ? "Turned Right" : "Turned Left") }
        if abs(roll) > 10 { parts.append(roll > 0 ? "Tilted Right" : "Tilted Left") }
        return parts.isEmpty ? "Facing Forward" : parts.joined(separator: ", ")
    }
    
    // MARK: - Eyes description
    var eyesDescription: String {
        let left = trackingData.isLeftEyeOpen ? "Open" : "Closed"
        let right = trackingData.isRightEyeOpen ? "Open" : "Closed"
        if left == right { return "Both \(left)" }
        return "L: \(left), R: \(right)"
    }
    
    // MARK: - Expression summary
    var expressionSummary: [String] {
        var expressions: [String] = []
        if trackingData.isSmiling { expressions.append("Smiling") }
        if trackingData.isMouthOpen { expressions.append("Mouth Open") }
        if trackingData.isBrowsRaised { expressions.append("Brows Raised") }
        if trackingData.isBrowsShifted { expressions.append("Brows Shifted") }
        if trackingData.isWearingGlasses { expressions.append("Wearing Glasses") }
        if expressions.isEmpty { expressions.append("Neutral") }
        return expressions
    }
    
    // MARK: - Landmark count
    var landmarkCount: Int {
        trackingData.landmarks.count / 2
    }
    
    // MARK: - Skin tone detection
    func detectSkinTone() {
        guard trackingData.hasFace else { return }
        isAnalyzingSkin = true
        
        cameraManager.capturePhoto { [weak self] image in
            guard let self = self, let image = image else {
                DispatchQueue.main.async { self?.isAnalyzingSkin = false }
                return
            }
            DispatchQueue.main.async {
                self.analyzeSkinTone(from: image)
                self.isAnalyzingSkin = false
            }
        }
    }
    
    private func analyzeSkinTone(from image: UIImage) {
        guard let cgImage = image.cgImage else { return }
        guard let skinColor = extractSkinColor(from: cgImage) else { return }
        
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        skinColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        
        skinToneHex = String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
        skinToneColor = Color(skinColor)
        
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        let index = Int((1 - luminance) * 100)
        
        for cat in skinCategories {
            if cat.range.contains(index) {
                skinToneName = cat.name
                skinTypeDescription = cat.desc
                return
            }
        }
    }
    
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
              let bytes = CFDataGetBytePtr(data) else { return nil }
        
        let bytesPerPixel = cgImage.bitsPerPixel / 8
        let bytesPerRow = cgImage.bytesPerRow
        
        var totalR: CGFloat = 0, totalG: CGFloat = 0, totalB: CGFloat = 0
        var count: CGFloat = 0
        
        for y in stride(from: startY, to: endY, by: 4) {
            for x in stride(from: startX, to: endX, by: 4) {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let r = CGFloat(bytes[offset]) / 255.0
                let g = CGFloat(bytes[offset + 1]) / 255.0
                let b = CGFloat(bytes[offset + 2]) / 255.0
                
                if isSkinColor(r: r, g: g, b: b) {
                    totalR += r; totalG += g; totalB += b; count += 1
                }
            }
        }
        
        guard count > 100 else { return nil }
        return UIColor(red: totalR / count, green: totalG / count, blue: totalB / count, alpha: 1)
    }
    
    private func isSkinColor(r: CGFloat, g: CGFloat, b: CGFloat) -> Bool {
        let isRGBOrdered = r > g && g > b
        let hasMin = r > 0.2 && g > 0.1 && b > 0.05
        let hasMax = r < 0.95 && g < 0.9 && b < 0.85
        let ratioOk = (r - g) < 0.3 && (g - b) < 0.3
        let maxV = max(r, g, b)
        let minV = min(r, g, b)
        let sat = maxV > 0 ? (maxV - minV) / maxV : 0
        return (isRGBOrdered || (r > b && g > b)) && hasMin && hasMax && ratioOk && sat < 0.5
    }
    
    func cleanup() {
        cameraManager.stop()
    }
}

// MARK: - Face Tracking View
struct FaceTrackingView: View {
    @StateObject private var viewModel = FaceTrackingViewModel()
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Camera feed with optional landmarks overlay
                ZStack {
                    FaceTrackingCameraView(cameraManager: viewModel.cameraManager)
                        .frame(maxWidth: .infinity)
                        .frame(height: UIScreen.main.bounds.height * 0.42)
                        .cornerRadius(20)
                    
                    // Landmarks overlay
                    if viewModel.showLandmarks && viewModel.trackingData.hasFace {
                        LandmarksOverlayView(landmarks: viewModel.trackingData.landmarks)
                            .frame(maxWidth: .infinity)
                            .frame(height: UIScreen.main.bounds.height * 0.42)
                            .cornerRadius(20)
                            .allowsHitTesting(false)
                    }
                    
                    // Status badge
                    VStack {
                        HStack {
                            FaceStatusBadge(
                                hasFace: viewModel.trackingData.hasFace,
                                faceCount: viewModel.trackingData.faceCount
                            )
                            Spacer()
                            Button {
                                viewModel.showLandmarks.toggle()
                            } label: {
                                Image(systemName: viewModel.showLandmarks ? "eye.fill" : "eye.slash.fill")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white)
                                    .padding(8)
                                    .background(Color.black.opacity(0.5))
                                    .clipShape(Circle())
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        Spacer()
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 5)
                
                // Tab picker
                Picker("Tab", selection: $viewModel.selectedTab) {
                    ForEach(FaceTrackingViewModel.TrackingTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                
                // Content for selected tab
                ScrollView {
                    switch viewModel.selectedTab {
                    case .overview:
                        OverviewTabView(viewModel: viewModel)
                    case .landmarks:
                        LandmarksTabView(viewModel: viewModel)
                    case .expressions:
                        ExpressionsTabView(viewModel: viewModel)
                    case .skinTone:
                        SkinToneTabView(viewModel: viewModel)
                    }
                }
                .padding(.top, 8)
            }
        }
        .navigationTitle("Face Tracking")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(viewModel.cameraManager.$faceTrackingData) { _ in
            viewModel.update()
        }
        .onDisappear {
            viewModel.cleanup()
        }
    }
}

// MARK: - Face Status Badge
struct FaceStatusBadge: View {
    let hasFace: Bool
    let faceCount: Int
    
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(hasFace ? Color.green : Color.red)
                .frame(width: 8, height: 8)
            Text(hasFace ? "\(faceCount) Face\(faceCount > 1 ? "s" : "")" : "No Face")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.6))
        .cornerRadius(12)
    }
}

// MARK: - Overview Tab
struct OverviewTabView: View {
    @ObservedObject var viewModel: FaceTrackingViewModel
    
    var body: some View {
        VStack(spacing: 12) {
            // Gender card
            InfoCard(title: "Gender Recognition", icon: viewModel.genderIcon) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(viewModel.genderString)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.white)
                        Text("Detected via Banuba SDK")
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                    }
                    Spacer()
                    Image(systemName: viewModel.genderIcon)
                        .font(.system(size: 40))
                        .foregroundColor(genderColor)
                }
            }
            
            // Head pose card
            InfoCard(title: "Head Pose", icon: "rotate.3d") {
                VStack(spacing: 8) {
                    Text(viewModel.headPoseDescription)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                    
                    HStack(spacing: 20) {
                        RotationGauge(label: "Pitch", value: viewModel.trackingData.headRotationX)
                        RotationGauge(label: "Yaw", value: viewModel.trackingData.headRotationY)
                        RotationGauge(label: "Roll", value: viewModel.trackingData.headRotationZ)
                    }
                }
            }
            
            // Quick stats
            HStack(spacing: 12) {
                StatCard(
                    title: "Landmarks",
                    value: "\(viewModel.landmarkCount)",
                    icon: "mappin.and.ellipse",
                    color: .blue
                )
                StatCard(
                    title: "Eyes",
                    value: viewModel.eyesDescription,
                    icon: "eye",
                    color: .purple
                )
                StatCard(
                    title: "Glasses",
                    value: viewModel.trackingData.isWearingGlasses ? "Yes" : "No",
                    icon: "eyeglasses",
                    color: .orange
                )
            }
            
            // Face rect
            if viewModel.trackingData.hasFace {
                InfoCard(title: "Face Bounding Box", icon: "rectangle.dashed") {
                    let r = viewModel.trackingData.faceRect
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("X: \(Int(r.origin.x))").foregroundColor(.gray)
                            Text("Y: \(Int(r.origin.y))").foregroundColor(.gray)
                        }
                        .font(.system(size: 13, design: .monospaced))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("W: \(Int(r.width))").foregroundColor(.gray)
                            Text("H: \(Int(r.height))").foregroundColor(.gray)
                        }
                        .font(.system(size: 13, design: .monospaced))
                        Spacer()
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }
    
    private var genderColor: Color {
        switch viewModel.trackingData.gender {
        case .male: return .blue
        case .female: return .pink
        default: return .gray
        }
    }
}

// MARK: - Landmarks Tab
struct LandmarksTabView: View {
    @ObservedObject var viewModel: FaceTrackingViewModel
    
    var body: some View {
        VStack(spacing: 12) {
            InfoCard(title: "Face Landmarks", icon: "mappin.and.ellipse") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(viewModel.landmarkCount) landmark points detected")
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                    
                    if viewModel.landmarkCount > 0 {
                        Text("Landmarks are displayed as green dots overlaid on the camera feed. Toggle visibility with the eye icon above.")
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                        
                        // Show first few landmark coordinates
                        let lms = viewModel.trackingData.landmarks
                        let displayCount = min(10, viewModel.landmarkCount)
                        
                        LazyVGrid(columns: [
                            GridItem(.flexible()),
                            GridItem(.flexible())
                        ], spacing: 6) {
                            ForEach(0..<displayCount, id: \.self) { i in
                                let x = lms[i * 2]
                                let y = lms[i * 2 + 1]
                                HStack(spacing: 4) {
                                    Text("#\(i)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(.blue)
                                    Text(String(format: "(%.1f, %.1f)", x, y))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(.gray)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        
                        if viewModel.landmarkCount > 10 {
                            Text("... and \(viewModel.landmarkCount - 10) more points")
                                .font(.system(size: 11))
                                .foregroundColor(.gray)
                                .italic()
                        }
                    }
                }
            }
            
            // Brows landmarks
            if !viewModel.trackingData.browsLandmarks.isEmpty {
                InfoCard(title: "Eyebrow Landmarks", icon: "eyebrow") {
                    Text("\(viewModel.trackingData.browsLandmarks.count / 2) points")
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                }
            }
            
            // Vertices
            if !viewModel.trackingData.vertices.isEmpty {
                InfoCard(title: "3D Face Mesh", icon: "cube") {
                    Text("\(viewModel.trackingData.vertices.count / 3) vertices")
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                }
            }
            
            // Ears landmarks
            if !viewModel.trackingData.earsLandmarks.isEmpty {
                InfoCard(title: "Ear Landmarks", icon: "ear") {
                    Text("\(viewModel.trackingData.earsLandmarks.count / 2) points")
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }
}

// MARK: - Expressions Tab
struct ExpressionsTabView: View {
    @ObservedObject var viewModel: FaceTrackingViewModel
    
    var body: some View {
        VStack(spacing: 12) {
            // Expression detection
            InfoCard(title: "Facial Expressions", icon: "face.smiling") {
                VStack(spacing: 10) {
                    ExpressionRow(name: "Smile", detected: viewModel.trackingData.isSmiling, icon: "face.smiling")
                    ExpressionRow(name: "Mouth Open", detected: viewModel.trackingData.isMouthOpen, icon: "mouth")
                    ExpressionRow(name: "Brows Raised", detected: viewModel.trackingData.isBrowsRaised, icon: "arrow.up")
                    ExpressionRow(name: "Brows Shifted", detected: viewModel.trackingData.isBrowsShifted, icon: "arrow.left.arrow.right")
                }
            }
            
            // Eyes state
            InfoCard(title: "Eyes State", icon: "eye") {
                HStack(spacing: 24) {
                    EyeIndicator(label: "Left Eye", isOpen: viewModel.trackingData.isLeftEyeOpen)
                    EyeIndicator(label: "Right Eye", isOpen: viewModel.trackingData.isRightEyeOpen)
                }
            }
            
            // Accessories
            InfoCard(title: "Accessories", icon: "eyeglasses") {
                HStack {
                    Image(systemName: "eyeglasses")
                        .foregroundColor(viewModel.trackingData.isWearingGlasses ? .green : .gray)
                    Text(viewModel.trackingData.isWearingGlasses ? "Glasses Detected" : "No Glasses")
                        .foregroundColor(.white)
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                }
            }
            
            // Lips detection
            InfoCard(title: "Lips Detection", icon: "mouth") {
                HStack {
                    Circle()
                        .fill(viewModel.trackingData.hasLipsDetected ? Color.green : Color.red)
                        .frame(width: 10, height: 10)
                    Text(viewModel.trackingData.hasLipsDetected ? "Lips Detected" : "Lips Not Detected")
                        .foregroundColor(.white)
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                }
            }
            
            // Action Units detail
            if !viewModel.trackingData.actionUnits.isEmpty {
                InfoCard(title: "Action Units", icon: "slider.horizontal.3") {
                    VStack(spacing: 6) {
                        let auNames = ["BrowDownL", "BrowDownR", "BrowInnerUp",
                                       "BrowOuterUpL", "BrowOuterUpR",
                                       "CheekPuff", "CheekSquintL", "CheekSquintR",
                                       "EyeBlinkL", "EyeBlinkR",
                                       "EyeLookDownL", "EyeLookDownR",
                                       "EyeLookInL", "EyeLookInR",
                                       "EyeLookOutL", "EyeLookOutR",
                                       "EyeLookUpL", "EyeLookUpR",
                                       "EyeSquintL", "EyeSquintR",
                                       "EyeWideL", "EyeWideR",
                                       "JawForward", "JawLeft", "JawOpen", "JawRight",
                                       "MouthClose", "MouthDimpleL", "MouthDimpleR",
                                       "MouthFrownL", "MouthFrownR",
                                       "MouthFunnel", "MouthLeft",
                                       "MouthLowerDownL", "MouthLowerDownR",
                                       "MouthPressL", "MouthPressR",
                                       "MouthPucker", "MouthRight",
                                       "MouthRollLower", "MouthRollUpper",
                                       "MouthShrugLower", "MouthShrugUpper",
                                       "MouthSmileL", "MouthSmileR",
                                       "MouthStretchL", "MouthStretchR",
                                       "MouthUpperUpL", "MouthUpperUpR",
                                       "NoseSneerL", "NoseSneerR",
                                       "TongueOut"]
                        
                        let aus = viewModel.trackingData.actionUnits
                        let count = min(aus.count, auNames.count)
                        
                        ForEach(0..<count, id: \.self) { i in
                            if aus[i] > 0.05 {
                                ActionUnitBar(name: auNames[i], value: aus[i])
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }
}

// MARK: - Skin Tone Tab
struct SkinToneTabView: View {
    @ObservedObject var viewModel: FaceTrackingViewModel
    
    var body: some View {
        VStack(spacing: 12) {
            // Skin tone result
            InfoCard(title: "Skin Tone Analysis", icon: "person.fill.viewfinder") {
                VStack(spacing: 12) {
                    HStack(spacing: 16) {
                        Circle()
                            .fill(viewModel.skinToneColor)
                            .frame(width: 60, height: 60)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text(viewModel.skinToneName)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(.white)
                            Text(viewModel.skinToneHex)
                                .font(.system(size: 14, design: .monospaced))
                                .foregroundColor(.gray)
                            if !viewModel.skinTypeDescription.isEmpty {
                                Text(viewModel.skinTypeDescription)
                                    .font(.system(size: 12))
                                    .foregroundColor(.gray)
                            }
                        }
                        Spacer()
                    }
                    
                    Button {
                        viewModel.detectSkinTone()
                    } label: {
                        HStack {
                            if viewModel.isAnalyzingSkin {
                                ProgressView()
                                    .tint(.white)
                                    .scaleEffect(0.8)
                            }
                            Text(viewModel.isAnalyzingSkin ? "Analyzing..." : "Detect Skin Tone")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(viewModel.trackingData.hasFace ? Color.blue : Color.gray)
                        .cornerRadius(12)
                    }
                    .disabled(!viewModel.trackingData.hasFace || viewModel.isAnalyzingSkin)
                }
            }
            
            // Gender with skin tone context
            InfoCard(title: "Gender + Skin Profile", icon: "person.2") {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: viewModel.genderIcon)
                                .foregroundColor(.blue)
                            Text(viewModel.genderString)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        
                        HStack(spacing: 6) {
                            Circle()
                                .fill(viewModel.skinToneColor)
                                .frame(width: 12, height: 12)
                            Text(viewModel.skinToneName)
                                .font(.system(size: 14))
                                .foregroundColor(.gray)
                        }
                    }
                    Spacer()
                }
            }
            
            // Fitzpatrick scale guide
            InfoCard(title: "Fitzpatrick Scale", icon: "paintpalette") {
                VStack(spacing: 6) {
                    ForEach(viewModel.skinCategories, id: \.name) { cat in
                        HStack {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(scaleColor(for: cat.name))
                                .frame(width: 20, height: 20)
                            Text(cat.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(viewModel.skinToneName == cat.name ? .white : .gray)
                            Spacer()
                            if viewModel.skinToneName == cat.name {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                                    .font(.system(size: 14))
                            }
                        }
                    }
                }
            }
            
            // Face attributes JSON (if available)
            if let attrs = viewModel.trackingData.faceAttributes, !attrs.isEmpty {
                InfoCard(title: "Raw Face Attributes", icon: "doc.text") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(attrs)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.green)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }
    
    private func scaleColor(for name: String) -> Color {
        switch name {
        case "Very Fair": return Color(red: 1.0, green: 0.92, blue: 0.82)
        case "Fair": return Color(red: 0.96, green: 0.84, blue: 0.70)
        case "Light": return Color(red: 0.87, green: 0.72, blue: 0.55)
        case "Medium": return Color(red: 0.76, green: 0.60, blue: 0.42)
        case "Tan": return Color(red: 0.60, green: 0.44, blue: 0.30)
        case "Dark": return Color(red: 0.44, green: 0.30, blue: 0.20)
        case "Very Dark": return Color(red: 0.30, green: 0.20, blue: 0.13)
        default: return .gray
        }
    }
    
    private var skinCategories: [(name: String, range: ClosedRange<Int>, desc: String)] {
        [
            ("Very Fair", 0...15, "Type I"),
            ("Fair", 16...30, "Type II"),
            ("Light", 31...45, "Type III"),
            ("Medium", 46...60, "Type IV"),
            ("Tan", 61...75, "Type V"),
            ("Dark", 76...90, "Type VI"),
            ("Very Dark", 91...100, "Type VI+"),
        ]
    }
}

// MARK: - Reusable Components

struct InfoCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundColor(.blue)
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.08))
        .cornerRadius(14)
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(color)
            Text(value)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.system(size: 10))
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.08))
        .cornerRadius(10)
    }
}

struct RotationGauge: View {
    let label: String
    let value: Float
    
    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.2), lineWidth: 3)
                    .frame(width: 40, height: 40)
                Circle()
                    .trim(from: 0, to: min(CGFloat(abs(value)) / 90.0, 1.0))
                    .stroke(value > 0 ? Color.green : Color.orange, lineWidth: 3)
                    .frame(width: 40, height: 40)
                    .rotationEffect(.degrees(-90))
                Text(String(format: "%.0f°", value))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
            }
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(.gray)
        }
    }
}

struct ExpressionRow: View {
    let name: String
    let detected: Bool
    let icon: String
    
    var body: some View {
        HStack {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(detected ? .green : .gray)
                .frame(width: 24)
            Text(name)
                .font(.system(size: 14))
                .foregroundColor(.white)
            Spacer()
            Image(systemName: detected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 16))
                .foregroundColor(detected ? .green : .gray.opacity(0.5))
        }
    }
}

struct EyeIndicator: View {
    let label: String
    let isOpen: Bool
    
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: isOpen ? "eye.fill" : "eye.slash.fill")
                .font(.system(size: 24))
                .foregroundColor(isOpen ? .green : .red)
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(.gray)
            Text(isOpen ? "Open" : "Closed")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isOpen ? .green : .red)
        }
        .frame(maxWidth: .infinity)
    }
}

struct ActionUnitBar: View {
    let name: String
    let value: Float
    
    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.gray)
                .frame(width: 120, alignment: .leading)
            
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.white.opacity(0.1))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(barColor)
                        .frame(width: geo.size.width * CGFloat(min(value, 1.0)))
                }
            }
            .frame(height: 8)
            
            Text(String(format: "%.2f", value))
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.gray)
                .frame(width: 36, alignment: .trailing)
        }
        .frame(height: 16)
    }
    
    var barColor: Color {
        if value > 0.7 { return .green }
        if value > 0.3 { return .yellow }
        return .orange
    }
}

// MARK: - Landmarks Overlay
struct LandmarksOverlayView: View {
    let landmarks: [Float]
    
    var body: some View {
        GeometryReader { _ in
            Canvas { context, size in
                let pointCount = landmarks.count / 2
                guard pointCount > 0 else { return }
                
                // Landmarks are in normalized coordinates (0-1 range typically)
                // or pixel coordinates - we need to scale them to fit the view
                var minX: Float = .greatestFiniteMagnitude
                var minY: Float = .greatestFiniteMagnitude
                var maxX: Float = -.greatestFiniteMagnitude
                var maxY: Float = -.greatestFiniteMagnitude
                
                for i in 0..<pointCount {
                    let x = landmarks[i * 2]
                    let y = landmarks[i * 2 + 1]
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                }
                
                let rangeX = maxX - minX
                let rangeY = maxY - minY
                guard rangeX > 0, rangeY > 0 else { return }
                
                // Add padding
                let padFactor: Float = 0.15
                let padX = rangeX * padFactor
                let padY = rangeY * padFactor
                let adjustedMinX = minX - padX
                let adjustedMinY = minY - padY
                let adjustedRangeX = rangeX + padX * 2
                let adjustedRangeY = rangeY + padY * 2
                
                for i in 0..<pointCount {
                    let rawX = landmarks[i * 2]
                    let rawY = landmarks[i * 2 + 1]
                    
                    // Normalize to 0...1 within face bounds then scale to view
                    let normX = CGFloat((rawX - adjustedMinX) / adjustedRangeX) * size.width
                    let normY = CGFloat((rawY - adjustedMinY) / adjustedRangeY) * size.height
                    
                    let point = CGPoint(x: normX, y: normY)
                    let dotPath = Path(ellipseIn: CGRect(
                        x: point.x - 2.5,
                        y: point.y - 2.5,
                        width: 5, height: 5
                    ))
                    context.fill(dotPath, with: .color(.green.opacity(0.8)))
                }
                
                // Draw connections for face outline
                drawConnections(context: &context, landmarks: landmarks,
                                pointCount: pointCount,
                                adjustedMinX: adjustedMinX, adjustedMinY: adjustedMinY,
                                adjustedRangeX: adjustedRangeX, adjustedRangeY: adjustedRangeY,
                                size: size)
            }
        }
    }
    
    private func drawConnections(context: inout GraphicsContext, landmarks: [Float],
                                 pointCount: Int,
                                 adjustedMinX: Float, adjustedMinY: Float,
                                 adjustedRangeX: Float, adjustedRangeY: Float,
                                 size: CGSize) {
        // Draw lines between consecutive landmarks for face contour (if enough points)
        guard pointCount >= 68 else { return }
        
        // Common 68-point face landmark connections
        let connections: [[Int]] = [
            // Jaw line (0-16)
            Array(0...16),
            // Right eyebrow (17-21)
            Array(17...21),
            // Left eyebrow (22-26)
            Array(22...26),
            // Nose bridge (27-30)
            Array(27...30),
            // Nose bottom (31-35)
            Array(31...35),
            // Right eye (36-41)
            [36, 37, 38, 39, 40, 41, 36],
            // Left eye (42-47)
            [42, 43, 44, 45, 46, 47, 42],
            // Outer lips (48-59)
            [48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 48],
            // Inner lips (60-67)
            [60, 61, 62, 63, 64, 65, 66, 67, 60],
        ]
        
        func point(at idx: Int) -> CGPoint {
            let rawX = landmarks[idx * 2]
            let rawY = landmarks[idx * 2 + 1]
            let normX = CGFloat((rawX - adjustedMinX) / adjustedRangeX) * size.width
            let normY = CGFloat((rawY - adjustedMinY) / adjustedRangeY) * size.height
            return CGPoint(x: normX, y: normY)
        }
        
        for group in connections {
            guard group.count >= 2 else { continue }
            var path = Path()
            path.move(to: point(at: group[0]))
            for i in 1..<group.count {
                path.addLine(to: point(at: group[i]))
            }
            context.stroke(path, with: .color(.green.opacity(0.4)), lineWidth: 1)
        }
    }
}

// MARK: - Face Tracking Camera View
// A dedicated UIViewRepresentable for face tracking that runs the camera
// without loading any AR effect, ensuring a clean raw camera feed.
struct FaceTrackingCameraView: UIViewRepresentable {
    let cameraManager: CameraManager

    func makeCoordinator() -> Coordinator {
        Coordinator(cameraManager: cameraManager)
    }

    func makeUIView(context: Context) -> EffectPlayerView {
        let effectView = EffectPlayerView()
        effectView.layer.cornerRadius = 20
        effectView.layer.masksToBounds = true
        effectView.contentMode = .scaleAspectFill
        effectView.backgroundColor = .black
        return effectView
    }

    func updateUIView(_ uiView: EffectPlayerView, context: Context) {
        context.coordinator.setupIfNeeded(effectView: uiView)
    }

    static func dismantleUIView(_ uiView: EffectPlayerView, coordinator: Coordinator) {
        // Cleanup handled by camera manager
    }

    class Coordinator {
        let cameraManager: CameraManager
        private var isSetUp = false

        init(cameraManager: CameraManager) {
            self.cameraManager = cameraManager
        }

        func setupIfNeeded(effectView: EffectPlayerView) {
            guard !isSetUp else { return }
            isSetUp = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self = self else { return }
                self.cameraManager.setupPlayer(
                    effectView: effectView,
                    effectName: nil,
                    enableFaceTracking: true
                )
            }
        }
    }
}

// MARK: - Preview
#Preview {
    NavigationStack {
        FaceTrackingView()
    }
}
