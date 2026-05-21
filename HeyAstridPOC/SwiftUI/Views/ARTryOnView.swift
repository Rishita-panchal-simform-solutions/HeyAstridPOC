//  ARTryOnView.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI
import BNBSdkApi
import BNBSdkCore
import Combine

// MARK: - AR Try-On View (SOW Feature)

struct ARTryOnView: View {

    @StateObject private var viewModel = ARTryOnViewModel()
    @StateObject private var cameraManager = CameraManager(cameraMode: .FrontCameraSession)
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: ShadeTab = .contouring

    enum ShadeTab { case contouring, lipstick }

#if DEBUG
    @State private var showFrameDebug = false
    @State private var showLiveDebugOverlay = false
    /// Drives the 2-second live-debug auto-refresh
    private let liveDebugTimer = Timer.publish(every: 2.0, on: .main, in: .common).autoconnect()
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

            // ── 2. Cheek landmark overlay ─────────────────────────────────────
            if viewModel.showCheekOverlay {
                CheekOverlay(
                    cheekRegions: viewModel.landmarkDetector.cheekRegions,
                    imageSize: viewModel.capturedImageSize,
                    fillColor: .purple.opacity(0.25),
                    strokeColor: .purple,
                    showCenterMarker: true
                )
                .ignoresSafeArea()
            }

            // ── 3. Overlay UI ─────────────────────────────────────────────────
            VStack(spacing: 0) {
                topBar
                Spacer()
                analysisOverlay
            }
            
#if DEBUG
            // ── 3.5 Live Debug Overlay ────────────────────────────────────────
            if showLiveDebugOverlay {
                VStack {
                    Spacer()
                        .frame(height: 80)
                    liveDebugPanel
                    Spacer()
                }
            }
#endif

            // ── 4. Floating mode toggle + shade carousel ──────────────────
            VStack(spacing: 0) {
                Spacer()
                shadePanel
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            viewModel.cameraManager = cameraManager
            Task {
                // Reduced from 800ms+200ms=1000ms to 300ms+100ms=400ms total
                try? await Task.sleep(nanoseconds: 300_000_000)
                viewModel.clearAllMakeupEffects()
                try? await Task.sleep(nanoseconds: 100_000_000)
                viewModel.startSession()
                if viewModel.showCheekOverlay {
                    viewModel.startLandmarkDetection()
                }
            }
        }
        .onDisappear {
            viewModel.stopLandmarkDetection()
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
        .onReceive(liveDebugTimer) { _ in
            // Auto-refresh live debug overlay every 2s so lighting changes show instantly
            guard showLiveDebugOverlay else { return }
            viewModel.refreshForLiveDebug()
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
            
            // Cheek overlay toggle
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    viewModel.showCheekOverlay.toggle()
                }
            } label: {
                Image(systemName: viewModel.showCheekOverlay ? "face.smiling.fill" : "face.smiling")
                    .font(.title2)
                    .foregroundStyle(viewModel.showCheekOverlay ? .purple : .white, .white.opacity(0.25))
            }

            Button {
                viewModel.resetSession()
                viewModel.cameraManager = cameraManager
                viewModel.startSession()
                viewModel.startLandmarkDetection()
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
            
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showLiveDebugOverlay.toggle()
                }
            } label: {
                Image(systemName: showLiveDebugOverlay ? "ant.fill" : "ant")
                    .font(.title2)
                    .foregroundStyle(showLiveDebugOverlay ? .cyan : .white, .white.opacity(0.25))
            }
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
                
                // Cheek detection status indicator
                if viewModel.showCheekOverlay {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(viewModel.hasCheeksDetected ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(viewModel.hasCheeksDetected 
                             ? "Cheeks detected (\(viewModel.cheekRegions.count))"
                             : "Detecting cheeks…")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.purple.opacity(0.6))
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
    
#if DEBUG
    // MARK: - Live Debug Panel
    
    @ViewBuilder
    private var liveDebugPanel: some View {
        if let info = viewModel.debugFrameInfo {
            VStack(alignment: .leading, spacing: 8) {
                // Header
                HStack {
                    Image(systemName: "ant.fill")
                        .foregroundColor(.cyan)
                    Text("Live Debug")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.cyan)
                    Spacer()
                    Text(info.processingStatus.rawValue)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(debugStatusColor(info.processingStatus))
                }
                
                Divider().background(Color.white.opacity(0.3))
                
                // Environment Row
                HStack(spacing: 12) {
                    debugMetric(icon: info.lightingCondition.icon, label: "Light", value: shortLightingLabel(info.lightingCondition), color: debugLightingColor(info.lightingCondition))
                    
                    debugMetric(icon: "circle.lefthalf.filled", label: "Shadow", value: info.shadowInfo.severityString, color: info.shadowInfo.impactsAccuracy ? .orange : .green)
                    
                    debugMetric(icon: "photo.on.rectangle", label: "BG", value: info.backgroundInfo.interferenceLevel, color: info.backgroundInfo.impactsAccuracy ? .orange : .green)
                }
                
                // Face Detection Row
                HStack(spacing: 12) {
                    debugMetric(icon: "face.smiling", label: "Face", value: info.faceDetectionInfo.faceDetected ? "OK" : "None", color: info.faceDetectionInfo.faceDetected ? .green : .red)
                    
                    debugMetric(icon: "viewfinder", label: "Center", value: info.faceDetectionInfo.faceCentered ? "Yes" : "No", color: info.faceDetectionInfo.faceCentered ? .green : .orange)
                    
                    debugMetric(icon: "ruler", label: "Dist", value: shortDistanceLabel(info.faceDetectionInfo.faceDistance), color: info.faceDetectionInfo.faceDistance == "optimal" ? .green : .orange)
                }
                
                // Performance Row
                HStack(spacing: 12) {
                    debugMetric(icon: "timer", label: "Latency", value: String(format: "%.0fms", info.performanceTiming.totalLatencyMs), color: info.performanceTiming.isRealTime ? .green : .orange)
                    
                    debugMetric(icon: "percent", label: "Conf", value: "\(Int(info.confidence * 100))%", color: info.confidence > 0.7 ? .green : (info.confidence > 0.5 ? .orange : .red))
                    
                    debugMetric(icon: "star.fill", label: "Quality", value: "\(Int(info.overallQualityScore * 100))%", color: qualityScoreColor(info.overallQualityScore))
                }
                
                // Skin Tone Result
                if info.faceDetectionInfo.faceDetected && info.confidence > 0 {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color(red: Double(info.rgbR)/255, green: Double(info.rgbG)/255, blue: Double(info.rgbB)/255))
                            .frame(width: 20, height: 20)
                        
                        Text("Fitz \(info.fitzpatrickType) · \(info.undertone.capitalized)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white)
                        
                        Spacer()
                        
                        Text(info.mlLabel)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(.white.opacity(0.6))
                    }
                }
                
                // Warnings (show first warning only in compact view)
                if let firstWarning = info.warnings.first {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9))
                            .foregroundColor(.orange)
                        Text(firstWarning.replacingOccurrences(of: "⚠️ ", with: ""))
                            .font(.system(size: 9))
                            .foregroundColor(.orange)
                            .lineLimit(1)
                    }
                }
            }
            .padding(12)
            .background(Color.black.opacity(0.75))
            .cornerRadius(12)
            .padding(.horizontal, 16)
        } else {
            // Show minimal info when no debug frame captured yet
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "ant.fill")
                        .foregroundColor(.cyan)
                    Text("Live Debug")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.cyan)
                    Spacer()
                    Text("Waiting for capture...")
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.6))
                }
                
                Text("Tap 📷 to capture frame for analysis")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.5))
            }
            .padding(12)
            .background(Color.black.opacity(0.75))
            .cornerRadius(12)
            .padding(.horizontal, 16)
        }
    }
    
    // MARK: - Debug Helper Views
    
    private func debugMetric(icon: String, label: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9))
                    .foregroundColor(color)
                Text(label)
                    .font(.system(size: 8))
                    .foregroundColor(.white.opacity(0.6))
            }
            Text(value)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundColor(color)
        }
        .frame(maxWidth: .infinity)
    }
    
    private func debugStatusColor(_ status: ProcessingStatus) -> Color {
        switch status {
        case .success: return .green
        case .partialSuccess: return .orange
        case .fallbackUsed: return .yellow
        case .failed: return .red
        }
    }
    
    private func debugLightingColor(_ condition: LightingCondition) -> Color {
        switch condition {
        case .veryLow: return .red
        case .low: return .orange
        case .normal: return .green
        case .bright: return .yellow
        case .veryBright: return .red
        }
    }
    
    private func shortLightingLabel(_ condition: LightingCondition) -> String {
        switch condition {
        case .veryLow: return "V.Low"
        case .low: return "Low"
        case .normal: return "OK"
        case .bright: return "Bright"
        case .veryBright: return "V.Bright"
        }
    }
    
    private func shortDistanceLabel(_ distance: String) -> String {
        switch distance {
        case "too_close": return "Close"
        case "too_far": return "Far"
        case "optimal": return "OK"
        default: return "?"
        }
    }
    
    private func qualityScoreColor(_ score: Float) -> Color {
        switch score {
        case 0.8...1.0: return .green
        case 0.6..<0.8: return .blue
        case 0.4..<0.6: return .orange
        default: return .red
        }
    }
#endif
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
