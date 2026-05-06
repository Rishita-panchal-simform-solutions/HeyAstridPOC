import SwiftUI
import AVFoundation

// MARK: - AR Try-On View (SOW Feature)

struct ARTryOnView: View {

    @StateObject private var viewModel = ARTryOnViewModel()
    @StateObject private var cameraManager = CameraSessionManager()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            // ── 1. Camera feed (background) ──────────────────────────────────
            if cameraManager.isRunning {
                CameraPreviewView(session: cameraManager.session)
                    .ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }

            // ── 2. Overlay UI ─────────────────────────────────────────────────
            VStack(spacing: 0) {
                topBar
                Spacer()
                analysisOverlay
                shadePanel
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            // Wire the camera manager into the ViewModel so it can pull frames
            viewModel.cameraManager = cameraManager
            cameraManager.start()
            // Small delay so the camera has time to produce at least one frame
            // before the analyser grabs it
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000)
                viewModel.startSession()
            }
        }
        .onDisappear {
            cameraManager.stop()
        }
        .alert("Camera Access Denied", isPresented: $cameraManager.permissionDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) { dismiss() }
        } message: {
            Text("Please allow camera access in Settings to use Face AR Try-On.")
        }
    }

    // MARK: - Sub-views

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white, .white.opacity(0.25))
            }

            Spacer()

            Text("Face AR Try-On")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)

            Spacer()

            Button {
                viewModel.resetSession()
                viewModel.cameraManager = cameraManager
                viewModel.startSession()
            } label: {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white, .white.opacity(0.25))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(
            LinearGradient(
                colors: [.black.opacity(0.6), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    @ViewBuilder
    private var analysisOverlay: some View {
        switch viewModel.sessionState {
        case .analyzing(let message):
            VStack(spacing: 10) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                    .scaleEffect(1.3)
                Text(message)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
            }
            .padding(20)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
            .padding(.bottom, 12)
            .transition(.opacity.combined(with: .scale))

        case .ready:
            if let active = viewModel.activeShade {
                ShadeDetailCard(shade: active)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

        case .error(let msg):
            Text(msg)
                .font(.system(size: 14))
                .foregroundColor(.red)
                .padding(12)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .padding(.bottom, 12)

        case .idle:
            Text("Tap ↺ to analyse your skin tone")
                .font(.system(size: 14))
                .foregroundColor(.white.opacity(0.8))
                .padding(.bottom, 12)

        case .requestingPermission:
            EmptyView()
        }
    }

    @ViewBuilder
    private var shadePanel: some View {
        if !viewModel.recommendedShades.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("RECOMMENDED SHADES")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
                    .kerning(1.2)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                ShadeCarouselView(
                    shades: viewModel.recommendedShades,
                    activeShade: Binding(
                        get: { viewModel.activeShade },
                        set: { if let shade = $0 { viewModel.switchShade(to: shade) } }
                    )
                )
            }
            .background(Color.black.opacity(0.5))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Preview

#Preview {
    ARTryOnView()
}
