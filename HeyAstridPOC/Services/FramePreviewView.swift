//  FramePreviewView.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

#if DEBUG
import SwiftUI
import Photos

/// Debug sheet shown when the user taps "📸 Capture Frame" in ARTryOnView.
/// Displays the raw camera frame, the sampled cheek region, and every
/// intermediate value that was fed into the ML model.
struct FramePreviewView: View {

    let info: DebugFrameInfo
    @Environment(\.dismiss) private var dismiss
    @State private var savedToPhotos = false
    @State private var saveError: String? = nil

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {

                    // ── Captured Frame ────────────────────────────────────────
                    sectionHeader("📸 Captured Camera Frame")

                    Image(uiImage: info.frameImage)
                        .resizable()
                        .scaledToFit()
                        .cornerRadius(14)
                        .shadow(radius: 6)
                        .padding(.horizontal)

                    // ── Cheek Sample ──────────────────────────────────────────
                    if let cheek = info.cheekImage {
                        sectionHeader("🔍 Sampled Cheek Region")

                        HStack(spacing: 16) {
                            Image(uiImage: cheek)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 100, height: 60)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.4), lineWidth: 1)
                                )

                            // Swatch of the actual sampled average colour
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color(red: Double(info.rgbR)/255,
                                            green: Double(info.rgbG)/255,
                                            blue: Double(info.rgbB)/255))
                                .frame(width: 60, height: 60)
                                .overlay(
                                    Text("Avg color")
                                        .font(.system(size: 9))
                                        .foregroundColor(.white.opacity(0.8))
                                        .padding(.top, 40)
                                )
                        }
                    }

                    // ── ML Pipeline Values ────────────────────────────────────
                    sectionHeader("🔬 ML Pipeline Values")

                    VStack(spacing: 0) {
                        pipelineRow(step: "1", title: "Raw RGB",
                                    value: info.rgbString,
                                    note: "Cheek pixel average (0–255)")
                        Divider().padding(.leading, 48)

                        pipelineRow(step: "2", title: "CIE Lab",
                                    value: info.labString,
                                    note: "L=lightness  a=red/green  b=yellow/blue")
                        Divider().padding(.leading, 48)

                        pipelineRow(step: "3", title: "ITA Angle",
                                    value: info.itaString,
                                    note: "Individual Typology Angle → Fitzpatrick range")
                        Divider().padding(.leading, 48)

                        pipelineRow(step: "4", title: "ML Input",
                                    value: "L, a, b  →  SkinToneClassifier.mlmodel",
                                    note: "3 numbers fed into the CoreML model")
                        Divider().padding(.leading, 48)

                        pipelineRow(step: "5", title: "ML Output",
                                    value: info.mlLabel,
                                    note: "Raw label returned by the model")
                    }
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    .padding(.horizontal)

                    // ── Final Result ──────────────────────────────────────────
                    sectionHeader("✅ Final Result")

                    VStack(spacing: 12) {
                        resultRow(label: "Fitzpatrick Type", value: info.fitzpatrickType)
                        resultRow(label: "Undertone",        value: info.undertone.capitalized)
                        resultRow(label: "Confidence",       value: info.confidenceString)
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    .padding(.horizontal)

                    // ── Save Button ───────────────────────────────────────────
                    saveButton

                    Spacer(minLength: 32)
                }
                .padding(.top, 8)
            }
            .navigationTitle("Frame Debug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: - Sub-views

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 4)
    }

    private func pipelineRow(step: String, title: String,
                              value: String, note: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            // Step badge
            Text(step)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 22, height: 22)
                .background(Color.blue)
                .clipShape(Circle())
                .padding(.leading, 14)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(value)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(.primary)
                Text(note)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 10)
    }

    private func resultRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .semibold))
        }
    }

    private var saveButton: some View {
        VStack(spacing: 8) {
            Button {
                saveFrameToPhotos()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: savedToPhotos ? "checkmark.circle.fill" : "square.and.arrow.down")
                    Text(savedToPhotos ? "Saved to Photos!" : "Save Frame to Photos")
                        .font(.system(size: 15, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(savedToPhotos ? Color.green : Color.blue)
                .foregroundColor(.white)
                .cornerRadius(12)
                .padding(.horizontal)
            }

            if let err = saveError {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
    }

    // MARK: - Save to Photos

    private func saveFrameToPhotos() {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            DispatchQueue.main.async {
                guard status == .authorized || status == .limited else {
                    saveError = "Photos permission denied. Enable in Settings."
                    return
                }
                UIImageWriteToSavedPhotosAlbum(info.frameImage, nil, nil, nil)
                savedToPhotos = true
                print("[FramePreviewView] Frame saved to Photos ✅")
            }
        }
    }
}

#Preview {
    FramePreviewView(info: DebugFrameInfo(
        frameImage: UIImage(systemName: "camera.fill")!,
        cheekImage: nil,
        rgbR: 200, rgbG: 160, rgbB: 120,
        labL: 68.4, labA: 13.2, labB: 24.5,
        itaDegrees: 32.1,
        mlLabel: "IV_warm",
        fitzpatrickType: "IV",
        undertone: "warm",
        confidence: 0.91))
}
#endif