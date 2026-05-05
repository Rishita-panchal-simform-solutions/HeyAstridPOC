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

// MARK: - Face Tracking Data Model
struct FaceTrackingData {
    // Basic detection
    var hasFace: Bool = false
    var faceCount: Int = 0
    var gender: BNBGender = .undefined
    
    // Face rect
    var faceRect: CGRect = .zero
    
    // Landmarks (x,y pairs flattened)
    var landmarks: [Float] = []
    
    // Head rotation (from action units)
    var headRotationX: Float = 0  // pitch
    var headRotationY: Float = 0  // yaw
    var headRotationZ: Float = 0  // roll
    var actionUnits: [Float] = []
    
    // Expressions
    var isSmiling: Bool = false
    var isMouthOpen: Bool = false
    var isBrowsRaised: Bool = false
    var isBrowsShifted: Bool = false
    var isWearingGlasses: Bool = false
    
    // Eyes
    var isLeftEyeOpen: Bool = true
    var isRightEyeOpen: Bool = true
    
    // Face attributes JSON string
    var faceAttributes: String? = nil
    
    // Skin-related
    var hasLipsDetected: Bool = false
    
    // Vertices (3D mesh)
    var vertices: [Float] = []
    
    // Brows landmarks
    var browsLandmarks: [Float] = []
    
    // Ears landmarks
    var earsLandmarks: [Float] = []
    
    // Embeddings (face match)
    var embeddings: [Float] = []
}

// MARK: - Frame Data Listener (Face + Gender Detection)
class FrameDataObserver: NSObject, BNBFrameDataListener {
    var onFrameProcessed: ((_ faceDetected: Bool, _ faceCount: Int, _ gender: BNBGender) -> Void)?
    var onDetailedFrameProcessed: ((_ data: FaceTrackingData) -> Void)?
    
    func onFrameDataProcessed(_ frameData: BNBFrameData?) {
        guard let frameData = frameData else {
            onFrameProcessed?(false, 0, .undefined)
            onDetailedFrameProcessed?(FaceTrackingData())
            return
        }
        
        guard let recognitionResult = frameData.getFrxRecognitionResult() else {
            onFrameProcessed?(false, 0, .undefined)
            onDetailedFrameProcessed?(FaceTrackingData())
            return
        }
        
        let faces = recognitionResult.getFaces()
        let faceCount = faces.count
        let hasFace = faces.contains(where: { $0.hasFace() })
        
        // Get gender from the first detected face
        var detectedGender: BNBGender = .undefined
        if let firstFace = faces.first(where: { $0.hasFace() }) {
            detectedGender = firstFace.getGender()
        }
        
        onFrameProcessed?(hasFace, faceCount, detectedGender)
        
        // Build detailed tracking data
        var trackingData = FaceTrackingData()
        trackingData.hasFace = hasFace
        trackingData.faceCount = faceCount
        trackingData.gender = detectedGender
        
        if let firstFace = faces.first(where: { $0.hasFace() }) {
            // Landmarks
            let lms = firstFace.getLandmarks()
            trackingData.landmarks = lms.map { $0.floatValue }
            
            // Face rect
            let rect = firstFace.getFaceRect()
            trackingData.faceRect = CGRect(
                x: CGFloat(rect.x), y: CGFloat(rect.y),
                width: CGFloat(rect.w), height: CGFloat(rect.h)
            )
            
            // Vertices
            let verts = firstFace.getVertices()
            trackingData.vertices = verts.map { $0.floatValue }
            
            // Brows landmarks
            let brows = firstFace.getBrowsLms()
            trackingData.browsLandmarks = brows.map { $0.floatValue }
            
            // Ears landmarks
            let ears = firstFace.getEarsLandmarks()
            trackingData.earsLandmarks = ears.map { $0.floatValue }
            
            // Lips detection
            trackingData.hasLipsDetected = firstFace.hasLipsDetected()
            
            // Embeddings
            let emb = firstFace.getEmbeddings()
            trackingData.embeddings = emb.map { $0.floatValue }
        }
        
        // Action units (head rotation + AU values)
        do {
            let auData = frameData.getActionUnits()
            let auFaces = auData.faces
            if let firstAU = auFaces.first {
                trackingData.headRotationX = firstAU.rotX
                trackingData.headRotationY = firstAU.rotY
                trackingData.headRotationZ = firstAU.rotZ
                trackingData.actionUnits = firstAU.units.map { $0.floatValue }
            }
        }
        
        // Expressions
        trackingData.isSmiling = frameData.getIsSmile()
        trackingData.isMouthOpen = frameData.getIsMouthOpen()
        trackingData.isBrowsRaised = frameData.getAreBrowsRaised()
        trackingData.isBrowsShifted = frameData.getAreBrowsShifted()
        trackingData.isWearingGlasses = frameData.getIsWearGlasses()
        
        // Eyes state
        do {
            let eyesState = frameData.getEyesState()
            trackingData.isLeftEyeOpen = eyesState.isOpenLeft
            trackingData.isRightEyeOpen = eyesState.isOpenRight
        }
        
        // Face attributes
        trackingData.faceAttributes = frameData.getFaceAttributes()
        
        onDetailedFrameProcessed?(trackingData)
    }
}

// MARK: - Camera Manager
class CameraManager: ObservableObject {
    @Published var isRunning = false
    @Published var currentEffect: BNBEffect?
    @Published var isFaceDetected = false
    @Published var faceCount: Int = 0
    @Published var detectedGender: BNBGender = .undefined
    @Published var faceTrackingData = FaceTrackingData()
    
    var player: Player?
    var cameraDevice: CameraDevice?
    var effectView: EffectPlayerView?
    private var cameraInput: Camera?
    private var frameDataObserver: FrameDataObserver?
    
    init(cameraMode: CameraSessionType = .FrontCameraSession) {
        cameraDevice = CameraDevice(cameraMode: cameraMode, captureSessionPreset: .hd1280x720)
    }
    
    func setupPlayer(effectView: EffectPlayerView, effectName: String? = nil, enableFaceTracking: Bool = false) {
        guard let cameraDevice = cameraDevice else { return }
        
        removeFaceTracking()
        player?.stop()
        player = nil
        cameraInput = nil
        
        // Match UIKit lifecycle: start camera, then create+connect player
        cameraDevice.start()
        
        player = Player()
        cameraInput = Camera(cameraDevice: cameraDevice)
        player?.use(input: cameraInput!, outputs: [effectView])
        player?.play()
        
        // Only set up face tracking when explicitly requested
        if enableFaceTracking {
            setupFaceTracking()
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
    
    private func setupFaceTracking() {
        guard let effectPlayer = player?.effectPlayer else { return }
        
        let observer = FrameDataObserver()
        observer.onFrameProcessed = { [weak self] hasFace, count, gender in
            DispatchQueue.main.async {
                self?.isFaceDetected = hasFace
                self?.faceCount = count
                self?.detectedGender = gender
            }
        }
        observer.onDetailedFrameProcessed = { [weak self] data in
            DispatchQueue.main.async {
                self?.faceTrackingData = data
            }
        }
        effectPlayer.add(observer)
        self.frameDataObserver = observer
    }
    
    private func removeFaceTracking() {
        guard let effectPlayer = player?.effectPlayer, let observer = frameDataObserver else { return }
        effectPlayer.remove(observer)
        frameDataObserver = nil
    }
    
    /// Returns a human-readable string for the detected gender
    var genderString: String {
        switch detectedGender {
        case .male:
            return "Male"
        case .female:
            return "Female"
        case .undefined:
            return "Unknown"
        @unknown default:
            return "Unknown"
        }
    }
    
    deinit {
        removeFaceTracking()
        stop()
        cameraInput = nil
        player = nil
    }
}

// MARK: - Camera View (UIViewRepresentable)
struct CameraView: UIViewRepresentable {
    let cameraManager: CameraManager
    let effectName: String?
    var enableFaceTracking: Bool = false
    
    func makeCoordinator() -> Coordinator {
        Coordinator(cameraManager: cameraManager, effectName: effectName, enableFaceTracking: enableFaceTracking)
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
        let enableFaceTracking: Bool
        private var isSetUp = false
        
        init(cameraManager: CameraManager, effectName: String?, enableFaceTracking: Bool) {
            self.cameraManager = cameraManager
            self.effectName = effectName
            self.enableFaceTracking = enableFaceTracking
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
                    enableFaceTracking: self.enableFaceTracking
                )
            }
        }
    }
}
