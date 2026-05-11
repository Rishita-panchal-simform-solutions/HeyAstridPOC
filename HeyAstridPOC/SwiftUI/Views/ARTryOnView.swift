//  ARTryOnView.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI
import BNBSdkApi
import BNBSdkCore

// MARK: - AR Try-On View (SOW Feature)

struct ARTryOnView: View {

    @StateObject private var viewModel = ARTryOnViewModel()
    @StateObject private var cameraManager = CameraManager(cameraMode: .FrontCameraSession)
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: ShadeTab = .contouring

    enum ShadeTab { case contouring, lipstick }

#if DEBUG
    @State private var showFrameDebug = false
#endif

    var body: some View {
        ZStack {
            // ── 1. Banuba camera feed with Makeup effect (background) ──────
            CameraView(
                cameraManager: cameraManager,
                effectName: "Makeup",
                enableFaceDetection: true
            )
            .ignoresSafeArea()

            // ── 2. Overlay UI ─────────────────────────────────────────────────
            VStack(spacing: 0) {
                topBar
                Spacer()
                analysisOverlay
            }

            // ── 3. Floating mode toggle + shade carousel ──────────────────
            VStack(spacing: 0) {
                Spacer()
                shadePanel
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            // Wire the Banuba camera manager into the ViewModel
            viewModel.cameraManager = cameraManager
            // CameraView handles setupPlayer internally;
            // delay slightly so the effect + player are ready, then clear
            // all default effects the Makeup config.js applies on load
            // (lipstick, contour, blush, foundation etc.)
            Task {
                try? await Task.sleep(nanoseconds: 800_000_000)
                viewModel.clearAllMakeupEffects()
                try? await Task.sleep(nanoseconds: 200_000_000)
                viewModel.startSession()
            }
        }
        .onDisappear {
            cameraManager.stop()
        }
        .onChange(of: viewModel.activeShade?.id) { _ in
            // Apply shade as contouring effect live on face via Banuba
            if let shade = viewModel.activeShade {
                viewModel.applyContouringShade(shade, using: cameraManager)
            } else {
                cameraManager.callJsMethod("Makeup.contour", params: "")
            }
        }
        .onChange(of: viewModel.activeLipstickShade?.id) { _ in
            // Apply shade as lipstick effect live on lips via Banuba
            if let shade = viewModel.activeLipstickShade {
                viewModel.applyLipstickShade(shade, using: cameraManager)
            } else {
                cameraManager.callJsMethod("Lips.clear", params: "")
            }
        }
#if DEBUG
        .sheet(isPresented: $showFrameDebug) {
            if let info = viewModel.debugFrameInfo {
                FramePreviewView(info: info)
            }
        }
#endif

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

#if DEBUG
            Button {
                viewModel.captureCurrentFrame()
                showFrameDebug = true
            } label: {
                Image(systemName: "camera.viewfinder")
                    .font(.title2)
                    .foregroundStyle(.yellow, .yellow.opacity(0.25))
            }
            .padding(.leading, 8)
#endif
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
            VStack(spacing: 16) {
                // Face guide oval — shown while "Looking for face…"
                if message.contains("face") {
                    Ellipse()
                        .strokeBorder(Color.white.opacity(0.8), lineWidth: 2)
                        .frame(width: 180, height: 240)
                        .overlay(
                            Text("Keep your face\ninside the oval")
                                .font(.system(size: 12, weight: .medium))
                                .multilineTextAlignment(.center)
                                .foregroundColor(.white.opacity(0.7))
                        )
                }

                HStack(spacing: 10) {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                        .scaleEffect(1.1)
                    Text(message)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
            }
            .padding(.bottom, 12)
            .transition(.opacity.combined(with: .scale))

        case .ready:
            VStack(spacing: 8) {
                // Show the detected skin tone as a small info chip
                if let tone = viewModel.skinToneResult {
                    HStack(spacing: 8) {
                        Image(systemName: "face.smiling")
                            .font(.system(size: 13))
                        Text("Fitzpatrick \(tone.fitzpatrickType) · \(tone.undertone.capitalized) · \(Int(tone.confidence * 100))% confidence")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Capsule())
                    .transition(.opacity)
                }

                if selectedTab == .contouring, let active = viewModel.activeShade {
                    ShadeDetailCard(shade: active)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if selectedTab == .lipstick, let activeLip = viewModel.activeLipstickShade {
                    ShadeDetailCard(shade: activeLip)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, 8)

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
        let hasShades = !viewModel.recommendedShades.isEmpty || !viewModel.recommendedLipstickShades.isEmpty
        if hasShades {
            VStack(spacing: 0) {

                // ── Floating mode toggle switches ──────────────────────────
                HStack(spacing: 0) {
                    ModeToggleButton(
                        icon: "wand.and.stars",
                        label: "Contouring",
                        isOn: Binding(
                            get: { selectedTab == .contouring },
                            set: { if $0 { selectedTab = .contouring } }
                        )
                    )
                    Divider()
                        .frame(width: 1, height: 28)
                        .background(Color.white.opacity(0.3))
                    ModeToggleButton(
                        icon: "mouth.fill",
                        label: "Lipstick",
                        isOn: Binding(
                            get: { selectedTab == .lipstick },
                            set: { if $0 { selectedTab = .lipstick } }
                        )
                    )
                }
                .background(
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(
                            Capsule().stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                )
                .clipShape(Capsule())
                .padding(.bottom, 12)
                .shadow(color: .black.opacity(0.4), radius: 8, y: 4)

                // ── Shade carousel for the active mode ────────────────────
                VStack(alignment: .leading, spacing: 4) {
                    if selectedTab == .contouring, !viewModel.recommendedShades.isEmpty {
                        Text("CONTOURING SHADES")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .kerning(1.2)
                            .padding(.horizontal, 20)
                            .padding(.top, 4)

                        ShadeCarouselView(
                            shades: viewModel.recommendedShades,
                            activeShade: Binding(
                                get: { viewModel.activeShade },
                                set: { if let s = $0 { viewModel.switchShade(to: s) } }
                            )
                        )
                    }

                    if selectedTab == .lipstick, !viewModel.recommendedLipstickShades.isEmpty {
                        Text("LIPSTICK SHADES")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .kerning(1.2)
                            .padding(.horizontal, 20)
                            .padding(.top, 4)

                        ShadeCarouselView(
                            shades: viewModel.recommendedLipstickShades,
                            activeShade: Binding(
                                get: { viewModel.activeLipstickShade },
                                set: { if let s = $0 { viewModel.switchLipstickShade(to: s) } }
                            )
                        )
                    }
                }
                .background(Color.black.opacity(0.45))
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Mode Toggle Button

private struct ModeToggleButton: View {
    let icon: String
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                isOn = true
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(label)
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundColor(isOn ? .black : .white.opacity(0.7))
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(
                Capsule()
                    .fill(isOn ? Color.white : Color.clear)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isOn)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Preview

#Preview {
    ARTryOnView()
}
