import SwiftUI
import BNBSdkApi
import BNBSdkCore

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
    @Published var skinToneName = "Tap to detect"
    @Published var skinTypeDescription = "Analyze your skin tone"
    @Published var hexCode = "#------"
    @Published var detectedColor: Color = .gray
    @Published var isDetecting = false
    @Published var history: [SkinToneResultModel] = []
    
    var cameraManager: CameraManager
    
    private let categories: [SkinToneCategory] = [
        SkinToneCategory(name: "Very Fair", range: 0...15, description: "Type I - Very light, always burns"),
        SkinToneCategory(name: "Fair", range: 16...30, description: "Type II - Light, burns easily"),
        SkinToneCategory(name: "Light", range: 31...45, description: "Type III - Light-medium, sometimes burns"),
        SkinToneCategory(name: "Medium", range: 46...60, description: "Type IV - Medium, rarely burns"),
        SkinToneCategory(name: "Tan", range: 61...75, description: "Type V - Medium-dark, very rarely burns"),
        SkinToneCategory(name: "Dark", range: 76...90, description: "Type VI - Dark, never burns"),
        SkinToneCategory(name: "Very Dark", range: 91...100, description: "Type VI+ - Very dark skin")
    ]
    
    init() {
        cameraManager = CameraManager(cameraMode: .FrontCameraSession)
    }
    
    func detectSkinTone() {
        isDetecting = true
        
        cameraManager.capturePhoto { [weak self] image in
            guard let self = self, let image = image else {
                DispatchQueue.main.async {
                    self?.isDetecting = false
                }
                return
            }
            
            DispatchQueue.main.async {
                self.analyzeSkinTone(from: image)
                self.isDetecting = false
            }
        }
    }
    
    private func analyzeSkinTone(from image: UIImage) {
        guard let cgImage = image.cgImage else { return }
        
        if let skinColor = extractSkinColor(from: cgImage) {
            let result = SkinToneResultModel(uiColor: skinColor)
            
            // Update UI
            detectedColor = result.color
            hexCode = result.hexCode
            
            // Calculate skin tone index
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            skinColor.getRed(&r, green: &g, blue: &b, alpha: &a)
            
            let luminance = 0.299 * r + 0.587 * g + 0.114 * b
            let skinToneIndex = Int((1 - luminance) * 100)
            
            // Find category
            for category in categories {
                if category.range.contains(skinToneIndex) {
                    skinToneName = category.name
                    skinTypeDescription = category.description
                    break
                }
            }
            
            // Add to history (max 5)
            history.append(result)
            if history.count > 5 {
                history.removeFirst()
            }
        } else {
            skinToneName = "Unable to detect"
            skinTypeDescription = "Try adjusting the camera angle or lighting"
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
              let bytes = CFDataGetBytePtr(data) else {
            return nil
        }
        
        let bytesPerPixel = cgImage.bitsPerPixel / 8
        let bytesPerRow = cgImage.bytesPerRow
        
        var totalR: CGFloat = 0
        var totalG: CGFloat = 0
        var totalB: CGFloat = 0
        var sampleCount: CGFloat = 0
        
        for y in stride(from: startY, to: endY, by: 4) {
            for x in stride(from: startX, to: endX, by: 4) {
                let offset = y * bytesPerRow + x * bytesPerPixel
                
                let r = CGFloat(bytes[offset]) / 255.0
                let g = CGFloat(bytes[offset + 1]) / 255.0
                let b = CGFloat(bytes[offset + 2]) / 255.0
                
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
        skinToneName = "Tap to detect"
        skinTypeDescription = "Analyze your skin tone"
        hexCode = "#------"
    }
    
    func cleanup() {
        cameraManager.stop()
    }
}

// MARK: - Skin Tone View
struct SkinToneView: View {
    @StateObject private var viewModel = SkinToneViewModel()
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ZStack {
            // Camera View — Full Screen
            CameraView(cameraManager: viewModel.cameraManager, effectName: "SkinTone", enableFaceDetection: false)
                .ignoresSafeArea()
            
            // Controls overlay
            VStack {
                Spacer()
                
                VStack(spacing: 16) {
                    // Result Container
                    VStack(spacing: 12) {
                        // Color Circle
                        Circle()
                            .fill(viewModel.detectedColor)
                            .frame(width: 80, height: 80)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: 3)
                            )
                        
                        // Skin Tone Name
                        Text(viewModel.skinToneName)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                        
                        // Hex Code
                        Text(viewModel.hexCode)
                            .font(.system(size: 16, weight: .medium, design: .monospaced))
                            .foregroundColor(.white.opacity(0.9))
                        
                        // Description
                        Text(viewModel.skinTypeDescription)
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                    }
                    .padding(.vertical, 20)
                    .padding(.horizontal, 16)
                    .background(Color.black.opacity(0.7))
                    .cornerRadius(20)
                    .padding(.horizontal, 20)
                    
                    // Detect Button
                    Button {
                        viewModel.detectSkinTone()
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.isDetecting {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            }
                            Text(viewModel.isDetecting ? "Detecting..." : "Detect Skin Tone")
                                .font(.system(size: 18, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(width: 240, height: 52)
                        .background(
                            LinearGradient(
                                colors: [Color.blue, Color.blue.opacity(0.8)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(26)
                        .shadow(color: Color.blue.opacity(0.4), radius: 8, y: 4)
                    }
                    .disabled(viewModel.isDetecting)
                    
                    // History
                    if !viewModel.history.isEmpty {
                        VStack(spacing: 8) {
                            Text("Recent Detections")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.7))
                            
                            HStack(spacing: 10) {
                                ForEach(viewModel.history) { result in
                                    VStack(spacing: 4) {
                                        Circle()
                                            .fill(result.color)
                                            .frame(width: 32, height: 32)
                                            .overlay(
                                                Circle()
                                                    .stroke(Color.white, lineWidth: 2)
                                            )
                                        Text(result.hexCode)
                                            .font(.system(size: 8, design: .monospaced))
                                            .foregroundColor(.white.opacity(0.7))
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.5))
                            .cornerRadius(12)
                        }
                    }
                    
                    // Action Buttons
                    HStack(spacing: 20) {
                        ActionButton(icon: "camera.rotate.fill") {
                            viewModel.rotateCamera()
                        }
                        
                        ActionButton(icon: "arrow.clockwise") {
                            viewModel.reset()
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(.vertical, 20)
                .background(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0),
                            Color.black.opacity(0.75),
                            Color.black.opacity(0.92)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea(edges: .bottom)
                )
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .navigationTitle("Skin Tone Detection")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black.opacity(0.5), for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onDisappear {
            viewModel.cleanup()
        }
    }
}

#Preview {
    NavigationStack {
        SkinToneView()
    }
}
