//  HandAccessoriesView.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI
import BNBSdkApi
import BNBSdkCore
import AVFoundation

// MARK: - Effect Configuration Model

enum EffectPreviewSource {
    case fromEffect(pathToEffect: String)
    case placeholder
}

struct EffectConfig: Identifiable, Equatable {
    let id = UUID()
    let effectName: String
    let preview: EffectPreviewSource
    
    static func == (lhs: EffectConfig, rhs: EffectConfig) -> Bool {
        lhs.effectName == rhs.effectName
    }
}

// MARK: - Hand Accessories View Model

final class HandAccessoriesViewModel: ObservableObject {
    static let effectBasePath = "HandTracking/"
    
    static let effects: [EffectConfig] = [
        .init(effectName: "test_gestures", preview: .fromEffect(pathToEffect: effectBasePath + "test_gestures")),
        .init(effectName: "test_HandSkelet", preview: .fromEffect(pathToEffect: effectBasePath + "test_HandSkelet")),
        .init(effectName: "test_Ring", preview: .fromEffect(pathToEffect: effectBasePath + "test_Ring")),
        .init(effectName: "test_Watch", preview: .fromEffect(pathToEffect: effectBasePath + "test_Watch")),
    ]
    
    @Published var selectedEffect: EffectConfig = effects.first!
    @Published var hintText: String = "Show your hand"
    
    private var player: Player?
    private var cameraDevice: CameraDevice?
    private var cameraInput: Camera?
    private var currentEffect: BNBEffect?
    private var isSetUp = false
    
    func setupPlayer(in effectView: EffectPlayerView) {
        guard !isSetUp else { return }
        isSetUp = true
        
        cameraDevice = CameraDevice(
            cameraMode: .BackCameraSession,
            captureSessionPreset: .hd1280x720
        )
        player = Player()
        cameraInput = Camera(cameraDevice: cameraDevice!)
        
        player?.use(input: cameraInput!, outputs: [effectView])
        player?.play()
        
        // Load first effect
        loadEffect(HandAccessoriesViewModel.effects.first!)
        
        // Start camera
        cameraDevice?.start()
    }
    
    func loadEffect(_ effect: EffectConfig) {
        selectedEffect = effect
        hintText = getHintText(for: effect.effectName)
        
        // Unload current effect first to avoid vertex source conflicts
        if currentEffect != nil {
            _ = player?.load(effect: "", sync: true)
            currentEffect = nil
        }
        
        currentEffect = player?.load(
            effect: HandAccessoriesViewModel.effectBasePath + effect.effectName,
            sync: true
        )
        print("[HandAccessories] Effect loaded: \(effect.effectName)")
    }
    
    func tearDown() {
        cameraDevice?.stop()
        player?.stop()
        player = nil
        cameraInput = nil
        cameraDevice = nil
        currentEffect = nil
    }
    
    private func getHintText(for effectName: String) -> String {
        switch effectName {
        case "test_gestures":
            return "Make hand gestures: Like, OK, Rock, Victory, Palm"
        case "test_HandSkelet":
            return "Show your hand to see skeleton tracking"
        case "test_Ring":
            return "Show your fingers to try on rings"
        case "test_Watch":
            return "Show your wrist to try on a watch"
        default:
            return "Show your hand"
        }
    }
}

// MARK: - Effect Button View

struct EffectButton: View {
    let effect: EffectConfig
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(isSelected ? Color.blue : Color.gray.opacity(0.3))
                        .frame(width: 70, height: 70)
                    
                    effectIcon
                        .font(.system(size: 30))
                        .foregroundColor(.white)
                }
                
                Text(effectDisplayName)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? .blue : .white)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 85)
        }
        .buttonStyle(.plain)
    }
    
    private var effectIcon: some View {
        Group {
            switch effect.effectName {
            case "test_gestures":
                Image(systemName: "hand.raised.fingers.spread.fill")
            case "test_HandSkelet":
                Image(systemName: "hand.point.up.braille.fill")
            case "test_Ring":
                Image(systemName: "circle.fill")
            case "test_Watch":
                Image(systemName: "applewatch")
            default:
                Image(systemName: "hand.raised.fill")
            }
        }
    }
    
    private var effectDisplayName: String {
        switch effect.effectName {
        case "test_gestures":
            return "Gestures"
        case "test_HandSkelet":
            return "Skeleton"
        case "test_Ring":
            return "Ring"
        case "test_Watch":
            return "Watch"
        default:
            return effect.effectName
        }
    }
}

// MARK: - Banuba Player UIViewController

final class HandAccessoriesPlayerViewController: UIViewController {
    
    weak var coordinator: HandAccessoriesPlayerRepresentable.Coordinator?
    let effectView = EffectPlayerView()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        
        effectView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(effectView)
        
        NSLayoutConstraint.activate([
            effectView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            effectView.topAnchor.constraint(equalTo: view.topAnchor),
            effectView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        
        effectView.contentMode = .scaleAspectFill
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.coordinator?.setupPlayer(in: self.effectView)
        }
    }
}

// MARK: - UIViewControllerRepresentable

struct HandAccessoriesPlayerRepresentable: UIViewControllerRepresentable {
    
    @ObservedObject var viewModel: HandAccessoriesViewModel
    
    func makeUIViewController(context: Context) -> HandAccessoriesPlayerViewController {
        let vc = HandAccessoriesPlayerViewController()
        vc.coordinator = context.coordinator
        context.coordinator.hostVC = vc
        return vc
    }
    
    func updateUIViewController(_ vc: HandAccessoriesPlayerViewController, context: Context) {
        // Update if needed
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }
    
    static func dismantleUIViewController(
        _ vc: HandAccessoriesPlayerViewController, coordinator: Coordinator) {
        coordinator.tearDown()
    }
    
    // MARK: Coordinator
    
    final class Coordinator: NSObject {
        
        let viewModel: HandAccessoriesViewModel
        weak var hostVC: HandAccessoriesPlayerViewController?
        
        init(viewModel: HandAccessoriesViewModel) {
            self.viewModel = viewModel
            super.init()
        }
        
        func setupPlayer(in effectView: EffectPlayerView) {
            viewModel.setupPlayer(in: effectView)
        }
        
        func tearDown() {
            viewModel.tearDown()
        }
    }
}

// MARK: - Hand Accessories View

struct HandAccessoriesView: View {
    
    @StateObject private var viewModel = HandAccessoriesViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var showCameraPermissionDeniedAlert = false
    
    var body: some View {
        ZStack(alignment: .top) {
            
            // Camera view
            HandAccessoriesPlayerRepresentable(viewModel: viewModel)
                .ignoresSafeArea()
            
            // Top bar
            topBar
            
            // Hint text
            hintTextBadge
            
            // Bottom effect selector
            bottomEffectSelector
        }
        .ignoresSafeArea()
        .onAppear {
            checkCameraPermission()
        }
        .alert("Camera Access Required", isPresented: $showCameraPermissionDeniedAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {
                dismiss()
            }
        } message: {
            Text("Please allow camera access in Settings to use hand tracking features.")
        }
    }
    
    // MARK: - Top Bar
    
    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.5), radius: 3, x: 0, y: 2)
            }
            .padding(.leading, 20)
            .padding(.top, 50)
            
            Spacer()
        }
    }
    
    // MARK: - Hint Text Badge
    
    private var hintTextBadge: some View {
        VStack {
            Spacer()
                .frame(height: 100)
            
            Text(viewModel.hintText)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.6))
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        )
                )
                .shadow(color: .black.opacity(0.3), radius: 5, x: 0, y: 2)
            
            Spacer()
        }
    }
    
    // MARK: - Bottom Effect Selector
    
    private var bottomEffectSelector: some View {
        VStack {
            Spacer()
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20) {
                    ForEach(HandAccessoriesViewModel.effects) { effect in
                        EffectButton(
                            effect: effect,
                            isSelected: viewModel.selectedEffect.effectName == effect.effectName
                        ) {
                            viewModel.loadEffect(effect)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }
            .background(
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.black.opacity(0),
                                Color.black.opacity(0.7),
                                Color.black.opacity(0.9)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .frame(height: 140)
        }
    }
    
    // MARK: - Camera Permission
    
    private func checkCameraPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
            
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if !granted {
                        showCameraPermissionDeniedAlert = true
                    }
                }
            }
            
        case .denied, .restricted:
            showCameraPermissionDeniedAlert = true
            
        @unknown default:
            showCameraPermissionDeniedAlert = true
        }
    }
}

// MARK: - Preview

#Preview {
    HandAccessoriesView()
}