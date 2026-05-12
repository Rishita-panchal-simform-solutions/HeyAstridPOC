//  HomeView.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI
import AVFoundation

// MARK: - Feature Model
struct Feature: Identifiable {
    let id = UUID()
    let title: String
    let icon: String
    let destination: FeatureDestination
}

enum FeatureDestination {
    case beauty
    case skinTone
    case handTracking
    case handAccessories
    case arTryOn
    case foundationSwatch
}

// MARK: - Home View
struct HomeView: View {

    // ── Hand Tracking full-screen cover state ─────────────────────────────────
    @State private var showBraceletTryOn = false
    @State private var showHandAccessories = false
    @State private var showARTryOn = false
    @State private var showFoundationSwatch = false
    @State private var showCameraPermissionDeniedAlert = false

    private let features: [Feature] = [
        Feature(title: "Beauty", icon: "sparkles", destination: .beauty),
        Feature(title: "Skin Tone Detection", icon: "person.fill.viewfinder", destination: .skinTone),
        Feature(title: "Hand Tracking", icon: "hand.raised.fill", destination: .handTracking),
        Feature(title: "Accessories on Wrist", icon: "applewatch", destination: .handAccessories),
        Feature(title: "Face AR Try-On (SOW)", icon: "face.smiling.inverse", destination: .arTryOn),
        Feature(title: "Foundation Arm Swatches", icon: "paintpalette.fill", destination: .foundationSwatch)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(features) { feature in
                    if feature.destination == .handTracking {
                        // ── Hand Tracking: permission check → fullScreenCover ──
                        Button {
                            requestCameraPermissionThenOpen(for: .handTracking)
                        } label: {
                            FeatureButton(feature: feature)
                        }
                        .buttonStyle(.plain)
                    } else if feature.destination == .handAccessories {
                        // ── Hand Accessories: permission check → fullScreenCover ──
                        Button {
                            requestCameraPermissionThenOpen(for: .handAccessories)
                        } label: {
                            FeatureButton(feature: feature)
                        }
                        .buttonStyle(.plain)
                    } else if feature.destination == .arTryOn {
                        // ── SOW: Face AR Try-On → fullScreenCover ────────────────
                        Button {
                            requestCameraPermissionThenOpen(for: .arTryOn)
                        } label: {
                            FeatureButton(feature: feature)
                        }
                        .buttonStyle(.plain)
                    } else if feature.destination == .foundationSwatch {
                        // ── Foundation Arm Swatches → fullScreenCover ─────────────
                        Button {
                            requestCameraPermissionThenOpen(for: .foundationSwatch)
                        } label: {
                            FeatureButton(feature: feature)
                        }
                        .buttonStyle(.plain)
                    } else {
                        NavigationLink {
                            destinationView(for: feature.destination)
                        } label: {
                            FeatureButton(feature: feature)
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Features")
        .background(Color(.systemBackground))
        // ── Full-screen AR try-on ─────────────────────────────────────────────
        .fullScreenCover(isPresented: $showBraceletTryOn) {
            BraceletTryOnView()
        }
        .fullScreenCover(isPresented: $showHandAccessories) {
            HandAccessoriesView()
        }
        .fullScreenCover(isPresented: $showARTryOn) {
            ARTryOnView()
        }
        .fullScreenCover(isPresented: $showFoundationSwatch) {
            FoundationSwatchView()
        }
        // ── Camera permission denied alert ────────────────────────────────────
        .alert("Camera Access Required", isPresented: $showCameraPermissionDeniedAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Please allow camera access in Settings so the hand tracking features can work.")
        }
    }

    // MARK: Private

    private func requestCameraPermissionThenOpen(for destination: FeatureDestination) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            if destination == .handTracking {
                showBraceletTryOn = true
            } else if destination == .handAccessories {
                showHandAccessories = true
            } else if destination == .arTryOn {
                showARTryOn = true
            } else if destination == .foundationSwatch {
                showFoundationSwatch = true
            }

        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        if destination == .handTracking {
                            showBraceletTryOn = true
                        } else if destination == .handAccessories {
                            showHandAccessories = true
                        } else if destination == .arTryOn {
                            showARTryOn = true
                        } else if destination == .foundationSwatch {
                            showFoundationSwatch = true
                        }
                    } else {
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

    @ViewBuilder
    private func destinationView(for destination: FeatureDestination) -> some View {
        switch destination {
        case .beauty:
            BeautyView()
        case .skinTone:
            SkinToneView()
        case .handTracking:
            // Fallback – not reached because we intercept above
            BraceletTryOnView()
        case .handAccessories:
            // Fallback – not reached because we intercept above
            HandAccessoriesView()
        case .arTryOn:
            // Fallback – not reached because we intercept above
            ARTryOnView()
        case .foundationSwatch:
            FoundationSwatchView()
        }
    }
}

// MARK: - Feature Button
struct FeatureButton: View {
    let feature: Feature
    
    var body: some View {
        HStack {
            Image(systemName: feature.icon)
                .font(.title2)
                .foregroundColor(.white)
                .frame(width: 40)
            
            Text(feature.title)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .foregroundColor(.white.opacity(0.7))
        }
        .padding(.horizontal, 20)
        .frame(height: 60)
        .background(Color.blue)
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
    }
}

// MARK: - Placeholder View
struct PlaceholderView: View {
    let title: String
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "clock.fill")
                .font(.system(size: 60))
                .foregroundColor(.gray)
            
            Text("Coming Soon")
                .font(.title)
                .fontWeight(.bold)
            
            Text("\(title) feature is not yet implemented.")
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .navigationTitle(title)
    }
}

#Preview {
    NavigationStack {
        HomeView()
    }
}