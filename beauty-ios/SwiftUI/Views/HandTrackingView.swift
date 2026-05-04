import SwiftUI
import BNBSdkApi
import BNBSdkCore

// MARK: - Accessory Model
struct AccessoryModel: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let effectMethod: String
    let icon: String
    
    static let accessories: [AccessoryModel] = [
        AccessoryModel(name: "None", effectMethod: "clear", icon: "xmark.circle"),
        AccessoryModel(name: "Gold Watch", effectMethod: "watch.gold", icon: "applewatch"),
        AccessoryModel(name: "Silver Watch", effectMethod: "watch.silver", icon: "applewatch"),
        AccessoryModel(name: "Smart Watch", effectMethod: "watch.smart", icon: "applewatch.watchface"),
        AccessoryModel(name: "Gold Bracelet", effectMethod: "bracelet.gold", icon: "link.circle"),
        AccessoryModel(name: "Silver Bracelet", effectMethod: "bracelet.silver", icon: "link.circle"),
        AccessoryModel(name: "Bead Bracelet", effectMethod: "bracelet.beads", icon: "circle.grid.2x2")
    ]
}

// MARK: - Hand Tracking View Model
class HandTrackingViewModel: ObservableObject {
    @Published var selectedAccessory: AccessoryModel? = nil
    @Published var infoText = "Show your hand to try on watches and bracelets"
    @Published var showPhotoSavedAlert = false
    
    var cameraManager: CameraManager
    
    init() {
        cameraManager = CameraManager(cameraMode: .FrontCameraSession)
    }
    
    func selectAccessory(_ accessory: AccessoryModel) {
        selectedAccessory = accessory
        
        if accessory.effectMethod == "clear" {
            cameraManager.callJsMethod("clear", params: "")
            infoText = "Show your hand to try on watches and bracelets"
        } else {
            cameraManager.callJsMethod("applyAccessory", params: accessory.effectMethod)
            infoText = "Wearing: \(accessory.name)"
        }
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
    
    func cleanup() {
        cameraManager.stop()
    }
}

// MARK: - Hand Tracking View
struct HandTrackingView: View {
    @StateObject private var viewModel = HandTrackingViewModel()
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 10) {
                // Camera View
                CameraView(cameraManager: viewModel.cameraManager, effectName: "HandTracking")
                    .frame(maxWidth: .infinity)
                    .frame(height: UIScreen.main.bounds.height * 0.55)
                    .cornerRadius(20)
                    .padding(.horizontal, 10)
                
                // Controls Container
                VStack(spacing: 15) {
                    // Info Label
                    Text(viewModel.infoText)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    // Accessories Scroll
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(AccessoryModel.accessories) { accessory in
                                AccessoryButton(
                                    accessory: accessory,
                                    isSelected: viewModel.selectedAccessory?.id == accessory.id
                                )
                                .onTapGesture {
                                    viewModel.selectAccessory(accessory)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .frame(height: 80)
                    
                    // Action Buttons
                    HStack(spacing: 20) {
                        ActionButton(icon: "camera.fill") {
                            viewModel.takePhoto()
                        }
                        
                        ActionButton(icon: "camera.rotate.fill") {
                            viewModel.rotateCamera()
                        }
                    }
                }
                .padding(.vertical, 15)
                .background(Color.black.opacity(0.7))
                
                Spacer()
            }
        }
        .navigationTitle("Hand Tracking")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            viewModel.cleanup()
        }
        .alert("Photo Saved", isPresented: $viewModel.showPhotoSavedAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Image was successfully saved to your photo library.")
        }
    }
}

// MARK: - Accessory Button
struct AccessoryButton: View {
    let accessory: AccessoryModel
    let isSelected: Bool
    
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: accessory.icon)
                .font(.title2)
                .foregroundColor(.white)
            
            Text(accessory.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(width: 100, height: 70)
        .background(isSelected ? Color.blue.opacity(0.3) : Color.white.opacity(0.2))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 2)
        )
    }
}

#Preview {
    NavigationStack {
        HandTrackingView()
    }
}
