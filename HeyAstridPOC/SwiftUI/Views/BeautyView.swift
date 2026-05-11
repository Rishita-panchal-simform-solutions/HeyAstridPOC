//  BeautyView.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI
import BNBSdkApi
import BNBSdkCore

// MARK: - Beauty Constants
struct BeautyDefaults {
    static let makeupArray = [
        ["Highlighting", "Makeup.highlighter", "Makeup.clear", "sparkle"],
        ["Contouring", "Makeup.contour", "Makeup.clear", "wand.and.stars"],
        ["Foundation", "Skin.color", "Makeup.clear", "paintbrush.fill"],
        ["Skin softening", "Skin.softening", "Makeup.clear", "drop.fill"],
        ["Blush", "Makeup.blushes", "Makeup.clear", "heart.fill"],
        ["Softlight", "Softlight.strength", "Makeup.clear", "sun.max.fill"],
        ["EyeLiner", "Makeup.eyeliner", "Makeup.clear", "pencil.tip"],
        ["Eyeshadow", "Makeup.eyeshadow", "Makeup.clear", "eye"],
        ["Eyelashes", "Makeup.lashes", "Makeup.clear", "eyes"],
        ["Matt lipstick", "Lips.matt", "Lips.clear", "paintbrush.pointed.fill"],
        ["Shiny lipstick", "Lips.shiny", "Lips.clear", "wand.and.stars.inverse"],
        ["Glitter lipstick", "Lips.glitter", "Lips.clear", "sparkles"],
    ]
    
    static let facebeautyArray = [
        ["Teeth whitening", "Teeth.whitening", "TeethWhitening.strength", "face.smiling"],
        ["Eyes morphing", "FaceMorph.eyes", "FaceMorph.clear", "eye"],
        ["Face morphing", "FaceMorph.face", "FaceMorph.clear", "person.crop.circle"],
        ["Nose morphing", "FaceMorph.nose", "FaceMorph.clear", "arrowtriangle.down.fill"],
        ["Skin softening", "Skin.softening", "Skin.softening", "drop.fill"],
        ["Skin coloring", "Skin.color", "Skin.clear", "paintpalette.fill"],
        ["Hair coloring", "Hair.color", "Hair.clear", "scissors"],
        ["Eyes coloring", "Eyes.color", "Eyes.clear", "eyedropper.halffull"],
        ["Eye flare", "Eyes.flare", "Eyes.flare", "sparkle"],
        ["Eyes whitening", "Eyes.whitening", "Eyes.whitening", "eye.circle"]
    ]
    
    static let colorArray: [Color] = [
        .white,
        Color(red: 0.26, green: 0.76, blue: 0.97),
        Color(red: 0.36, green: 0.07, blue: 0.97),
        Color(red: 0.85, green: 0.25, blue: 0.48),
        Color(red: 0.94, green: 0.50, blue: 0.35),
        Color(red: 0.97, green: 0.78, blue: 0.35),
        Color(red: 0.72, green: 0.89, blue: 0.59),
        .black
    ]
    
    static let uiColorArray: [UIColor] = [
        .white,
        UIColor(red: 0.26, green: 0.76, blue: 0.97, alpha: 1),
        UIColor(red: 0.36, green: 0.07, blue: 0.97, alpha: 1),
        UIColor(red: 0.85, green: 0.25, blue: 0.48, alpha: 1),
        UIColor(red: 0.94, green: 0.50, blue: 0.35, alpha: 1),
        UIColor(red: 0.97, green: 0.78, blue: 0.35, alpha: 1),
        UIColor(red: 0.72, green: 0.89, blue: 0.59, alpha: 1),
        .black
    ]
    
    // Foundation skin-tone colors
    static let foundationColors: [Color] = [
        Color(red: 0.96, green: 0.87, blue: 0.75),
        Color(red: 0.93, green: 0.80, blue: 0.65),
        Color(red: 0.87, green: 0.72, blue: 0.55),
        Color(red: 0.76, green: 0.60, blue: 0.42),
        Color(red: 0.60, green: 0.44, blue: 0.30),
        Color(red: 0.44, green: 0.30, blue: 0.20),
        Color(red: 0.30, green: 0.20, blue: 0.13),
    ]
    
    static let foundationUIColors: [UIColor] = [
        UIColor(red: 0.96, green: 0.87, blue: 0.75, alpha: 1),
        UIColor(red: 0.93, green: 0.80, blue: 0.65, alpha: 1),
        UIColor(red: 0.87, green: 0.72, blue: 0.55, alpha: 1),
        UIColor(red: 0.76, green: 0.60, blue: 0.42, alpha: 1),
        UIColor(red: 0.60, green: 0.44, blue: 0.30, alpha: 1),
        UIColor(red: 0.44, green: 0.30, blue: 0.20, alpha: 1),
        UIColor(red: 0.30, green: 0.20, blue: 0.13, alpha: 1),
    ]
    
    // Lipstick colors
    static let lipstickColors: [Color] = [
        Color(red: 0.80, green: 0.20, blue: 0.20),
        Color(red: 0.90, green: 0.35, blue: 0.40),
        Color(red: 0.85, green: 0.25, blue: 0.48),
        Color(red: 0.75, green: 0.25, blue: 0.35),
        Color(red: 0.65, green: 0.18, blue: 0.25),
        Color(red: 0.80, green: 0.50, blue: 0.45),
        Color(red: 0.55, green: 0.15, blue: 0.15),
    ]
    
    static let lipstickUIColors: [UIColor] = [
        UIColor(red: 0.80, green: 0.20, blue: 0.20, alpha: 1),
        UIColor(red: 0.90, green: 0.35, blue: 0.40, alpha: 1),
        UIColor(red: 0.85, green: 0.25, blue: 0.48, alpha: 1),
        UIColor(red: 0.75, green: 0.25, blue: 0.35, alpha: 1),
        UIColor(red: 0.65, green: 0.18, blue: 0.25, alpha: 1),
        UIColor(red: 0.80, green: 0.50, blue: 0.45, alpha: 1),
        UIColor(red: 0.55, green: 0.15, blue: 0.15, alpha: 1),
    ]
}

// MARK: - Effect Item Model
struct EffectItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let colorMethod: String
    let clearMethod: String
    let icon: String
    
    var usesIntensity: Bool {
        ["Teeth whitening", "Eyes morphing", "Face morphing", "Nose morphing", 
         "Softlight", "Eye flare", "Eyes whitening", "Skin smoothing", "Skin softening"].contains(name)
    }
    
    var canImportImage: Bool {
        ["Eyeshadow", "Eyeliner", "Eyelashes", "Contouring", "Highlighting", "Blush"].contains(name)
    }
    
    var isFoundation: Bool {
        name == "Foundation"
    }
    
    var isLipstick: Bool {
        ["Matt lipstick", "Shiny lipstick", "Glitter lipstick"].contains(name)
    }
}

// MARK: - Per-effect Slider State
struct EffectSliderState {
    var colorIndex: Float = 0
    var alpha: Float = 0.5
    var intensity: Float = 0.5
}

// MARK: - Beauty View Model
class BeautyViewModel: ObservableObject {
    @Published var selectedCategory = 0
    @Published var selectedEffectIndex: Int? = nil
    @Published var effectStates: [String: EffectSliderState] = [:]
    @Published var showImagePicker = false
    @Published var showPhotoSavedAlert = false
    
    var cameraManager: CameraManager
    
    // MARK: - Current effect key
    private func stateKey(category: Int, index: Int) -> String {
        "\(category)-\(index)"
    }
    
    private var currentKey: String? {
        guard let index = selectedEffectIndex else { return nil }
        return stateKey(category: selectedCategory, index: index)
    }
    
    // MARK: - Per-effect accessors
    var colorValue: Float {
        get { currentKey.flatMap { effectStates[$0]?.colorIndex } ?? 0 }
        set { if let key = currentKey { effectStates[key, default: EffectSliderState()].colorIndex = newValue } }
    }
    
    var alphaValue: Float {
        get { currentKey.flatMap { effectStates[$0]?.alpha } ?? 0.5 }
        set { if let key = currentKey { effectStates[key, default: EffectSliderState()].alpha = newValue } }
    }
    
    var intensityValue: Float {
        get { currentKey.flatMap { effectStates[$0]?.intensity } ?? 0.5 }
        set { if let key = currentKey { effectStates[key, default: EffectSliderState()].intensity = newValue } }
    }
    
    var effectsArray: [EffectItem] {
        let array = selectedCategory == 0 ? BeautyDefaults.makeupArray : BeautyDefaults.facebeautyArray
        return array.map { EffectItem(name: $0[0], colorMethod: $0[1], clearMethod: $0[2], icon: $0[3]) }
    }
    
    var currentEffect: EffectItem? {
        guard let index = selectedEffectIndex else { return nil }
        return effectsArray[index]
    }
    
    var currentColorPalette: [Color] {
        guard let effect = currentEffect else { return BeautyDefaults.colorArray }
        if effect.isFoundation { return BeautyDefaults.foundationColors }
        if effect.isLipstick { return BeautyDefaults.lipstickColors }
        return BeautyDefaults.colorArray
    }
    
    var currentUIColorPalette: [UIColor] {
        guard let effect = currentEffect else { return BeautyDefaults.uiColorArray }
        if effect.isFoundation { return BeautyDefaults.foundationUIColors }
        if effect.isLipstick { return BeautyDefaults.lipstickUIColors }
        return BeautyDefaults.uiColorArray
    }
    
    var currentColor: UIColor {
        let palette = currentUIColorPalette
        let index = max(0, min(Int(colorValue), palette.count - 1))
        return palette[index]
    }
    
    func isColorDark(at index: Int) -> Bool {
        let palette = currentUIColorPalette
        guard index < palette.count else { return false }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        palette[index].getRed(&r, green: &g, blue: &b, alpha: &a)
        return (0.299 * r + 0.587 * g + 0.114 * b) < 0.5
    }
    
    var showColorControls: Bool {
        guard let effect = currentEffect else { return false }
        return !effect.usesIntensity
    }
    
    var showIntensityControl: Bool {
        currentEffect?.usesIntensity ?? false
    }
    
    init() {
        cameraManager = CameraManager(cameraMode: .FrontCameraSession)
    }
    
    func clearAllEffects() {
        // Clear all makeup effects to show a clean face
        cameraManager.callJsMethod("Makeup.clear", params: "")
        cameraManager.callJsMethod("Lips.clear", params: "")
        cameraManager.callJsMethod("Skin.clear", params: "")
        cameraManager.callJsMethod("FaceMorph.clear", params: "")
        cameraManager.callJsMethod("Teeth.whitening", params: "0")
        cameraManager.callJsMethod("Eyes.whitening", params: "0")
        cameraManager.callJsMethod("Eyes.flare", params: "0")
        cameraManager.callJsMethod("Softlight.strength", params: "0")
        cameraManager.callJsMethod("Skin.softening", params: "0")
        cameraManager.callJsMethod("Hair.clear", params: "")
        cameraManager.callJsMethod("Eyes.clear", params: "")
    }
    
    func applyEffect() {
        guard let effect = currentEffect else { return }
        if effect.usesIntensity {
            cameraManager.callJsMethod(effect.colorMethod, params: "\(intensityValue)")
        } else {
            let colorString = currentColor.getColorStringRepresentation(withAlpha: alphaValue)
            cameraManager.callJsMethod(effect.colorMethod, params: colorString)
        }
    }
    
    func clearEffect() {
        guard let effect = currentEffect else { return }
        cameraManager.callJsMethod(effect.clearMethod, params: "")
    }
    
    func selectEffect(at index: Int) {
        if selectedEffectIndex == index {
            clearEffect()
            selectedEffectIndex = nil
        } else {
            selectedEffectIndex = index
            // Restore previously saved state for this effect (defaults if first time)
            applyEffect()
        }
    }
    
    func changeCategory(to category: Int) {
        selectedCategory = category
        selectedEffectIndex = nil
        clearAllEffects()
    }
    
    func takePhoto() {
        cameraManager.capturePhoto { [weak self] image in
            if let image = image {
                UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                self?.showPhotoSavedAlert = true
            }
        }
    }
    
    func rotateCamera() {
        cameraManager.switchCamera()
    }
    
    func resetPlayer() {
        if let effectView = cameraManager.effectView {
            cameraManager.setupPlayer(effectView: effectView, effectName: "Makeup")
            // Clear default effects after a short delay to ensure effect is loaded
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.clearAllEffects()
            }
        }
    }
    
    func importImage(url: URL) {
        guard let effect = currentEffect else { return }
        let colorString = currentColor.getColorStringRepresentation(withAlpha: alphaValue)
        cameraManager.callJsMethod(effect.colorMethod, params: colorString)
        cameraManager.callJsMethod(effect.colorMethod, params: url.path)
    }
    
    func cleanup() {
        cameraManager.stop()
    }
}

// MARK: - Beauty View
struct BeautyView: View {
    @StateObject private var viewModel = BeautyViewModel()
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            // Camera — full screen
            CameraView(cameraManager: viewModel.cameraManager, effectName: "Makeup")
                .ignoresSafeArea()
                .onAppear {
                    // Clear all default effects after the effect loads
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        viewModel.clearAllEffects()
                    }
                }
            
            // Controls overlay pinned to the bottom
            VStack {
                Spacer()
                
                VStack(spacing: 12) {
                    // Segment Control
                    Picker("Category", selection: $viewModel.selectedCategory) {
                        Text("Makeup").tag(0)
                        Text("Face Beauty").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .onChange(of: viewModel.selectedCategory) { _, newValue in
                        viewModel.changeCategory(to: newValue)
                    }
                    
                    // Effects Collection
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(Array(viewModel.effectsArray.enumerated()), id: \.element.id) { index, effect in
                                    EffectIconButton(
                                        icon: effect.icon,
                                        name: effect.name,
                                        isSelected: viewModel.selectedEffectIndex == index
                                    )
                                    .id(index)
                                    .onTapGesture {
                                        viewModel.selectEffect(at: index)
                                        withAnimation {
                                            proxy.scrollTo(index, anchor: .center)
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                    .frame(height: 72)
                    
                    // Color Selection + Alpha
                    if viewModel.showColorControls {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(0..<viewModel.currentColorPalette.count, id: \.self) { index in
                                    ColorRadioButton(
                                        color: viewModel.currentColorPalette[index],
                                        isSelected: Int(viewModel.colorValue) == index,
                                        isDark: viewModel.isColorDark(at: index)
                                    )
                                    .onTapGesture {
                                        viewModel.colorValue = Float(index)
                                        viewModel.applyEffect()
                                    }
                                }
                            }
                            .padding(.horizontal)
                        }
                        
                        HStack {
                            Text("Alpha")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.7))
                                .frame(width: 50, alignment: .leading)
                            
                            Slider(
                                value: Binding(
                                    get: { viewModel.alphaValue },
                                    set: { viewModel.alphaValue = $0; viewModel.applyEffect() }
                                ),
                                in: 0...1
                            )
                        }
                        .padding(.horizontal)
                    }
                    
                    // Intensity Control
                    if viewModel.showIntensityControl {
                        HStack {
                            Text("Intensity")
                                .foregroundColor(.white)
                                .frame(width: 70, alignment: .leading)
                            
                            Slider(
                                value: Binding(
                                    get: { viewModel.intensityValue },
                                    set: { viewModel.intensityValue = $0; viewModel.applyEffect() }
                                ),
                                in: 0...1
                            )
                        }
                        .padding(.horizontal)
                    }
                    
                    // Action Buttons
                    HStack(spacing: 20) {
                        ActionButton(icon: "xmark.circle.fill") {
                            viewModel.clearEffect()
                        }
                        
                        if viewModel.currentEffect?.canImportImage == true {
                            ActionButton(icon: "photo.fill") {
                                viewModel.showImagePicker = true
                            }
                        }
                        
                        ActionButton(icon: "camera.fill") {
                            viewModel.takePhoto()
                        }
                        
                        ActionButton(icon: "camera.rotate.fill") {
                            viewModel.rotateCamera()
                        }
                        
                        ActionButton(icon: "arrow.clockwise") {
                            viewModel.resetPlayer()
                        }
                    }
                    .padding(.top, 8)
                }
                .padding(.vertical, 12)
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
        .navigationTitle("Beauty")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black.opacity(0.5), for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onDisappear {
            viewModel.cleanup()
        }
        .alert("Photo Saved", isPresented: $viewModel.showPhotoSavedAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Image was successfully saved to your photo library.")
        }
        .sheet(isPresented: $viewModel.showImagePicker) {
            ImagePicker { url in
                if let url = url {
                    viewModel.importImage(url: url)
                }
            }
        }
    }
}

// MARK: - Effect Icon Button
struct EffectIconButton: View {
    let icon: String
    let name: String
    let isSelected: Bool
    
    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(isSelected ? Color.blue : Color.white.opacity(0.10))
                    .frame(width: 50, height: 50)
                
                if isSelected {
                    Circle()
                        .stroke(Color.blue.opacity(0.5), lineWidth: 2)
                        .frame(width: 56, height: 56)
                }
                
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(isSelected ? .white : .white.opacity(0.7))
            }
            .frame(width: 56, height: 56)
            
            if isSelected {
                Text(name)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .frame(width: 60)
            }
        }
        .contentShape(Circle())
    }
}

// MARK: - Color Radio Button
struct ColorRadioButton: View {
    let color: Color
    let isSelected: Bool
    var isDark: Bool = false
    
    var body: some View {
        ZStack {
            Circle()
                .fill(color)
                .frame(width: 32, height: 32)
            
            if isSelected {
                Circle()
                    .stroke(Color.blue, lineWidth: 3)
                    .frame(width: 38, height: 38)
                
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(isDark ? .white : .black.opacity(0.7))
            }
        }
        .frame(width: 38, height: 38)
    }
}

// MARK: - Action Button
struct ActionButton: View {
    let icon: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.2))
                .clipShape(Circle())
        }
    }
}

// MARK: - Image Picker
struct ImagePicker: UIViewControllerRepresentable {
    var onImageSelected: (URL?) -> Void
    @Environment(\.dismiss) private var dismiss
    
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = .photoLibrary
        picker.allowsEditing = false
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: ImagePicker
        
        init(_ parent: ImagePicker) {
            self.parent = parent
        }
        
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            if let image = info[.originalImage] as? UIImage {
                let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                let outputUrl = documentsPath.appendingPathComponent("makeup.png")
                
                try? FileManager.default.removeItem(at: outputUrl)
                
                if let imageData = image.pngData() {
                    try? imageData.write(to: outputUrl)
                    parent.onImageSelected(outputUrl)
                }
            }
            
            parent.dismiss()
        }
        
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - UIColor Extension
extension UIColor {
    func getColorStringRepresentation(withAlpha alpha: Float) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return "\(Float(r)) \(Float(g)) \(Float(b)) \(alpha)"
    }
}

#Preview {
    NavigationStack {
        BeautyView()
    }
}