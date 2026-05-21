//  CameraManager.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI
import BNBSdkApi
import BNBSdkCore

// MARK: - EffectPlayerView Wrapper
struct EffectPlayerViewWrapper: UIViewRepresentable {
    @Binding var player: Player?
    let cameraDevice: CameraDevice
    let effectName: String?
    var onEffectLoaded: ((BNBEffect?) -> Void)?
    
    func makeUIView(context: Context) -> EffectPlayerView {
        let effectView = EffectPlayerView()
        effectView.layer.cornerRadius = 20
        effectView.layer.masksToBounds = true
        effectView.contentMode = .scaleAspectFill
        effectView.backgroundColor = .darkGray
        return effectView
    }
    
    func updateUIView(_ uiView: EffectPlayerView, context: Context) {
        // Player setup is handled by coordinator
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator {
        var parent: EffectPlayerViewWrapper
        
        init(_ parent: EffectPlayerViewWrapper) {
            self.parent = parent
        }
    }
}

// MARK: - Face Detection Listener
class FaceDetectionObserver: NSObject, BNBFrameDataListener {
    var onFaceDetected: ((_ hasFace: Bool, _ gender: BNBGender) -> Void)?
    
    func onFrameDataProcessed(_ frameData: BNBFrameData?) {
        guard let frameData = frameData,
              let recognitionResult = frameData.getFrxRecognitionResult() else {
            onFaceDetected?(false, .undefined)
            return
        }
        
        let faces = recognitionResult.getFaces()
        let hasFace = faces.contains(where: { $0.hasFace() })
        var gender: BNBGender = .undefined
        if let firstFace = faces.first(where: { $0.hasFace() }) {
            gender = firstFace.getGender()
        }
        onFaceDetected?(hasFace, gender)
    }
}

// MARK: - Camera Manager
class CameraManager: ObservableObject {
    @Published var isRunning = false
    @Published var currentEffect: BNBEffect?
    @Published var isFaceDetected = false
    @Published var detectedGender: BNBGender = .undefined
    
    var player: Player?
    var cameraDevice: CameraDevice?
    var effectView: EffectPlayerView?
    private var cameraInput: Camera?
    private var faceDetectionObserver: FaceDetectionObserver?
    
    init(cameraMode: CameraSessionType = .FrontCameraSession) {
        // Use 640×480 instead of HD — 3× fewer pixels → faster snapshots & Vision
        cameraDevice = CameraDevice(cameraMode: cameraMode, captureSessionPreset: .vga640x480)
    }
    
    func setupPlayer(effectView: EffectPlayerView, effectName: String? = nil, enableFaceDetection: Bool = false) {
        guard let cameraDevice = cameraDevice else { return }
        
        removeFaceDetection()
        player?.stop()
        player = nil
        cameraInput = nil
        
        // Match UIKit lifecycle: start camera, then create+connect player
        cameraDevice.start()
        
        player = Player()
        cameraInput = Camera(cameraDevice: cameraDevice)
        player?.use(input: cameraInput!, outputs: [effectView])
        player?.play()
        
        if enableFaceDetection {
            setupFaceDetection()
        }
        
        if let effectName = effectName {
            currentEffect = player?.load(effect: effectName)
        }
        
        self.effectView = effectView
        isRunning = true
    }
    
    func start() {
        cameraDevice?.start()
        isRunning = true
    }
    
    func stop() {
        cameraDevice?.stop()
        player?.stop()
        isRunning = false
    }
    
    func switchCamera() {
        cameraDevice?.switchMode()
    }

    /// Snapshot exactly what is rendered on the EffectPlayerView (matches Banuba's output color).
    func snapshotRenderedFrame() -> UIImage? {
        guard let effectView = effectView else { return nil }
        let renderer = UIGraphicsImageRenderer(bounds: effectView.bounds)
        return renderer.image { ctx in
            effectView.drawHierarchy(in: effectView.bounds, afterScreenUpdates: false)
        }
    }

    /// Snapshot at a reduced size for fast skin-tone analysis — preserves aspect ratio, max 224pt on longest side.
    func snapshotForAnalysis() -> UIImage? {
        guard let effectView = effectView else { return nil }
        let bounds = effectView.bounds
        let maxDim: CGFloat = 224
        let scale = maxDim / max(bounds.width, bounds.height)
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            effectView.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: false)
        }
    }
    
    func capturePhoto(completion: @escaping (UIImage?) -> Void) {
        guard let effectView = effectView else {
            completion(nil)
            return
        }
        
        let imageOutput = Frame<UIImage>() { image in
            DispatchQueue.main.async {
                completion(image)
            }
        }
        
        player?.use(outputs: [effectView, imageOutput])
        
        // Reset to normal output after capture
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self, let effectView = self.effectView else { return }
            self.player?.use(outputs: [effectView])
        }
    }
    
    func callJsMethod(_ method: String, params: String) {
        currentEffect?.callJsMethod(method, params: params)
    }
    
    /// Returns a human-readable string for the detected gender
    var genderString: String {
        switch detectedGender {
        case .male: return "Male"
        case .female: return "Female"
        case .undefined: return "Unknown"
        @unknown default: return "Unknown"
        }
    }
    
    private func setupFaceDetection() {
        guard let effectPlayer = player?.effectPlayer else { return }
        let observer = FaceDetectionObserver()
        observer.onFaceDetected = { [weak self] hasFace, gender in
            DispatchQueue.main.async {
                self?.isFaceDetected = hasFace
                self?.detectedGender = gender
            }
        }
        effectPlayer.add(observer)
        self.faceDetectionObserver = observer
    }
    
    private func removeFaceDetection() {
        guard let effectPlayer = player?.effectPlayer, let observer = faceDetectionObserver else { return }
        effectPlayer.remove(observer)
        faceDetectionObserver = nil
    }
    
    deinit {
        removeFaceDetection()
        stop()
        cameraInput = nil
        player = nil
    }
}

// MARK: - Camera View (UIViewRepresentable)
struct CameraView: UIViewRepresentable {
    let cameraManager: CameraManager
    let effectName: String?
    var enableFaceDetection: Bool = false
    
    func makeCoordinator() -> Coordinator {
        Coordinator(cameraManager: cameraManager, effectName: effectName, enableFaceDetection: enableFaceDetection)
    }
    
    func makeUIView(context: Context) -> EffectPlayerView {
        let effectView = EffectPlayerView()
        effectView.layer.cornerRadius = 20
        effectView.layer.masksToBounds = true
        effectView.contentMode = .scaleAspectFill
        effectView.backgroundColor = .darkGray
        return effectView
    }
    
    func updateUIView(_ uiView: EffectPlayerView, context: Context) {
        // Set up the player once the view is in the hierarchy
        context.coordinator.setupIfNeeded(effectView: uiView)
    }
    
    static func dismantleUIView(_ uiView: EffectPlayerView, coordinator: Coordinator) {
        // Cleanup is handled by camera manager
    }
    
    class Coordinator {
        let cameraManager: CameraManager
        let effectName: String?
        let enableFaceDetection: Bool
        private var isSetUp = false
        
        init(cameraManager: CameraManager, effectName: String?, enableFaceDetection: Bool) {
            self.cameraManager = cameraManager
            self.effectName = effectName
            self.enableFaceDetection = enableFaceDetection
        }
        
        func setupIfNeeded(effectView: EffectPlayerView) {
            guard !isSetUp else { return }
            isSetUp = true
            // Small delay to let the Metal layer attach to the window
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self = self else { return }
                self.cameraManager.setupPlayer(
                    effectView: effectView,
                    effectName: self.effectName,
                    enableFaceDetection: self.enableFaceDetection
                )
            }
        }
    }
}