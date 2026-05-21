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
    @State private var selectedSection: DebugSection = .overview

    enum DebugSection: String, CaseIterable {
        case overview = "Overview"
        case pipeline = "ML Pipeline"
        case environment = "Environment"
        case performance = "Performance"
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Custom tab bar - outside ScrollView for better touch handling
                customTabBar
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color(.systemBackground))
                
                ScrollView {
                    VStack(spacing: 16) {
                        // Status banner
                        statusBanner
                        
                        // Content based on selected section
                        switch selectedSection {
                        case .overview:
                            overviewSection
                        case .pipeline:
                            pipelineSection
                        case .environment:
                            environmentSection
                        case .performance:
                            performanceSection
                        }

                        // Save Button
                        saveButton

                        Spacer(minLength: 32)
                    }
                    .padding(.top, 8)
                }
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
    
    // MARK: - Status Banner
    
    private var statusBanner: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: info.processingStatus.icon)
                    .font(.title2)
                    .foregroundColor(statusColor)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.processingStatus.rawValue)
                        .font(.headline)
                        .foregroundColor(statusColor)
                    Text(info.statusMessage)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Quality: \(info.qualityGrade)")
                        .font(.caption)
                        .fontWeight(.medium)
                    Text("\(Int(info.overallQualityScore * 100))%")
                        .font(.title3)
                        .fontWeight(.bold)
                        .foregroundColor(qualityColor)
                }
            }
            
            // Warnings
            if !info.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(info.warnings, id: \.self) { warning in
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundColor(.orange)
                            Text(warning)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
    }
    
    private var statusColor: Color {
        switch info.processingStatus {
        case .success: return .green
        case .partialSuccess: return .orange
        case .fallbackUsed: return .yellow
        case .failed: return .red
        }
    }
    
    private var qualityColor: Color {
        switch info.overallQualityScore {
        case 0.8...1.0: return .green
        case 0.6..<0.8: return .blue
        case 0.4..<0.6: return .orange
        default: return .red
        }
    }
    
    // MARK: - Custom Tab Bar
    
    private var customTabBar: some View {
        HStack(spacing: 0) {
            ForEach(DebugSection.allCases, id: \.self) { section in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        selectedSection = section
                    }
                } label: {
                    Text(section.rawValue)
                        .font(.system(size: 13, weight: selectedSection == section ? .semibold : .regular))
                        .foregroundColor(selectedSection == section ? .white : .primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(selectedSection == section ? Color.accentColor : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
            }
        }
        .padding(4)
        .background(Color(.systemGray5))
        .cornerRadius(10)
    }

    // MARK: - Overview Section
    
    private var overviewSection: some View {
        VStack(spacing: 20) {
            // Captured Frame
            sectionHeader("📸 Captured Camera Frame")
            
            ZStack {
                Image(uiImage: info.frameImage)
                    .resizable()
                    .scaledToFit()
                    .cornerRadius(14)
                
                // Overlay cheek polygons
                GeometryReader { geo in
                    let imageSize = info.frameImage.size
                    let viewSize = geo.size
                    let scale = min(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
                    let offsetX = (viewSize.width - imageSize.width * scale) / 2
                    let offsetY = (viewSize.height - imageSize.height * scale) / 2
                    
                    Canvas { ctx, _ in
                        // Draw left cheek polygon
                        if let leftPoly = info.leftCheekPolygon, leftPoly.count >= 3 {
                            let viewPts = leftPoly.map { pt -> CGPoint in
                                let imgX = pt.x * imageSize.width
                                let imgY = (1.0 - pt.y) * imageSize.height
                                return CGPoint(x: imgX * scale + offsetX, y: imgY * scale + offsetY)
                            }
                            var path = Path()
                            path.move(to: viewPts[0])
                            for pt in viewPts.dropFirst() { path.addLine(to: pt) }
                            path.closeSubpath()
                            ctx.fill(path, with: .color(info.usedLandmarkCheeks ? Color.green.opacity(0.25) : Color.orange.opacity(0.25)))
                            ctx.stroke(path, with: .color(info.usedLandmarkCheeks ? .green : .orange), lineWidth: 2)
                        }
                        
                        // Draw right cheek polygon
                        if let rightPoly = info.rightCheekPolygon, rightPoly.count >= 3 {
                            let viewPts = rightPoly.map { pt -> CGPoint in
                                let imgX = pt.x * imageSize.width
                                let imgY = (1.0 - pt.y) * imageSize.height
                                return CGPoint(x: imgX * scale + offsetX, y: imgY * scale + offsetY)
                            }
                            var path = Path()
                            path.move(to: viewPts[0])
                            for pt in viewPts.dropFirst() { path.addLine(to: pt) }
                            path.closeSubpath()
                            ctx.fill(path, with: .color(info.usedLandmarkCheeks ? Color.green.opacity(0.25) : Color.orange.opacity(0.25)))
                            ctx.stroke(path, with: .color(info.usedLandmarkCheeks ? .green : .orange), lineWidth: 2)
                        }
                    }
                }
            }
            .shadow(radius: 6)
            .padding(.horizontal)
            
            // Cheek Sample
            if let cheek = info.cheekImage {
                sectionHeader("🔍 Sampled Cheek Region")
                
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(info.usedLandmarkCheeks ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(info.cheekSourceString)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(info.usedLandmarkCheeks ? .green : .orange)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(.systemGray5))
                    .clipShape(Capsule())
                    
                    HStack(spacing: 16) {
                        Image(uiImage: cheek)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 100, height: 60)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(info.usedLandmarkCheeks ? Color.green.opacity(0.6) : Color.orange.opacity(0.6), lineWidth: 2)
                            )
                        
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(red: Double(info.rgbR)/255, green: Double(info.rgbG)/255, blue: Double(info.rgbB)/255))
                            .frame(width: 60, height: 60)
                            .overlay(
                                Text("Avg color")
                                    .font(.system(size: 9))
                                    .foregroundColor(.white.opacity(0.8))
                                    .padding(.top, 40)
                            )
                    }
                }
            }
            
            // Final Result
            sectionHeader("✅ Final Result")
            
            VStack(spacing: 12) {
                resultRow(label: "Fitzpatrick Type", value: info.fitzpatrickType)
                resultRow(label: "Undertone", value: info.undertone.capitalized)
                resultRow(label: "Confidence", value: info.confidenceString)
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .padding(.horizontal)
        }
    }
    
    // MARK: - ML Pipeline Section
    
    private var pipelineSection: some View {
        VStack(spacing: 20) {
            sectionHeader("🔬 ML Pipeline Values")
            
            VStack(spacing: 0) {
                pipelineRow(step: "1", title: "Raw RGB", value: info.rgbString, note: "Cheek pixel average (0–255)")
                Divider().padding(.leading, 48)
                
                pipelineRow(step: "2", title: "CIE Lab", value: info.labString, note: "L=lightness  a=red/green  b=yellow/blue")
                Divider().padding(.leading, 48)
                
                pipelineRow(step: "3", title: "ITA Angle", value: info.itaString, note: "Individual Typology Angle → Fitzpatrick range")
                Divider().padding(.leading, 48)
                
                pipelineRow(step: "4", title: "ML Input", value: "L, a, b  →  SkinToneClassifier.mlmodel", note: "3 numbers fed into the CoreML model")
                Divider().padding(.leading, 48)
                
                pipelineRow(step: "5", title: "ML Output", value: info.mlLabel, note: "Raw label returned by the model")
            }
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .padding(.horizontal)
            
            // Face Detection Info
            sectionHeader("👤 Face Detection")
            
            VStack(spacing: 0) {
                detailRow(icon: "face.smiling", label: "Face Detected", value: info.faceDetectionInfo.faceDetected ? "Yes" : "No", color: info.faceDetectionInfo.faceDetected ? .green : .red)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "percent", label: "Face Confidence", value: "\(Int(info.faceDetectionInfo.faceConfidence * 100))%", color: nil)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "arrow.up.left.and.arrow.down.right", label: "Face Area", value: "\(Int(info.faceDetectionInfo.faceArea * 100))% of frame", color: nil)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "viewfinder", label: "Face Centered", value: info.faceDetectionInfo.faceCentered ? "Yes" : "No", color: info.faceDetectionInfo.faceCentered ? .green : .orange)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "ruler", label: "Distance", value: info.faceDetectionInfo.faceDistance.replacingOccurrences(of: "_", with: " ").capitalized, color: info.faceDetectionInfo.faceDistance == "optimal" ? .green : .orange)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "point.topleft.down.to.point.bottomright.curvepath", label: "Landmarks", value: "\(info.faceDetectionInfo.faceLandmarksCount)", color: nil)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "eye", label: "Both Cheeks Visible", value: info.faceDetectionInfo.cheeksVisible ? "Yes" : "No", color: info.faceDetectionInfo.cheeksVisible ? .green : .orange)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "square.grid.3x3", label: "Skin Pixels", value: "\(info.faceDetectionInfo.skinPixelsDetected)", color: nil)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "chart.pie", label: "Skin Coverage", value: "\(Int(info.faceDetectionInfo.skinCoverage * 100))%", color: nil)
            }
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .padding(.horizontal)
        }
    }
    
    // MARK: - Environment Section
    
    private var environmentSection: some View {
        VStack(spacing: 20) {
            // Lighting Conditions
            sectionHeader("💡 Lighting Conditions")
            
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: info.lightingCondition.icon)
                        .font(.title)
                        .foregroundColor(lightingColor)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(info.lightingCondition.rawValue)
                            .font(.headline)
                        Text(info.lightingCondition.isAcceptable ? "Acceptable for analysis" : "May affect accuracy")
                            .font(.caption)
                            .foregroundColor(info.lightingCondition.isAcceptable ? .green : .orange)
                    }
                    
                    Spacer()
                    
                    Circle()
                        .fill(lightingColor)
                        .frame(width: 12, height: 12)
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .padding(.horizontal)
            
            // Shadow Detection
            sectionHeader("🌗 Shadow Detection")
            
            VStack(spacing: 0) {
                detailRow(icon: "circle.lefthalf.filled", label: "Shadow Present", value: info.shadowInfo.hasShadow ? "Yes" : "No", color: info.shadowInfo.hasShadow ? .orange : .green)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "gauge", label: "Shadow Intensity", value: info.shadowInfo.severityString, color: info.shadowInfo.shadowIntensity > 0.4 ? .orange : nil)
                Divider().padding(.leading, 48)
                
                HStack(spacing: 12) {
                    Image(systemName: "arrow.left.circle")
                        .font(.system(size: 16))
                        .frame(width: 24)
                        .foregroundColor(.secondary)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Left Cheek Shadow")
                            .font(.system(size: 13, weight: .medium))
                        ProgressView(value: Double(info.shadowInfo.leftCheekShadow))
                            .tint(info.shadowInfo.leftCheekShadow > 0.4 ? .orange : .blue)
                    }
                    
                    Text("\(Int(info.shadowInfo.leftCheekShadow * 100))%")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                Divider().padding(.leading, 48)
                
                HStack(spacing: 12) {
                    Image(systemName: "arrow.right.circle")
                        .font(.system(size: 16))
                        .frame(width: 24)
                        .foregroundColor(.secondary)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Right Cheek Shadow")
                            .font(.system(size: 13, weight: .medium))
                        ProgressView(value: Double(info.shadowInfo.rightCheekShadow))
                            .tint(info.shadowInfo.rightCheekShadow > 0.4 ? .orange : .blue)
                    }
                    
                    Text("\(Int(info.shadowInfo.rightCheekShadow * 100))%")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "arrow.left.arrow.right", label: "Asymmetry Score", value: "\(Int(info.shadowInfo.asymmetryScore * 100))%", color: info.shadowInfo.asymmetryScore > 0.3 ? .orange : nil)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "mappin", label: "Affected Area", value: info.shadowInfo.affectedArea, color: nil)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "exclamationmark.triangle", label: "Impacts Accuracy", value: info.shadowInfo.impactsAccuracy ? "Yes" : "No", color: info.shadowInfo.impactsAccuracy ? .red : .green)
            }
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .padding(.horizontal)
            
            // Background Analysis
            sectionHeader("🖼️ Background Analysis")
            
            VStack(spacing: 0) {
                detailRow(icon: "photo.on.rectangle.angled", label: "Interference", value: info.backgroundInfo.hasInterference ? "Detected" : "Clear", color: info.backgroundInfo.hasInterference ? .orange : .green)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "waveform.path.ecg", label: "Edge Variance", value: info.backgroundInfo.interferenceLevel, color: nil)
                Divider().padding(.leading, 48)
                
                HStack(spacing: 12) {
                    Image(systemName: "person.crop.rectangle")
                        .font(.system(size: 16))
                        .frame(width: 24)
                        .foregroundColor(.secondary)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Face Boundary Clarity")
                            .font(.system(size: 13, weight: .medium))
                        ProgressView(value: Double(info.backgroundInfo.faceBoundaryClarity))
                            .tint(info.backgroundInfo.faceBoundaryClarity > 0.5 ? .green : .orange)
                    }
                    
                    Text("\(Int(info.backgroundInfo.faceBoundaryClarity * 100))%")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "paintpalette", label: "Color Cast", value: info.backgroundInfo.colorCastDetected ? "Detected" : "None", color: info.backgroundInfo.colorCastDetected ? .orange : .green)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "cube.box", label: "Est. Objects", value: "\(info.backgroundInfo.estimatedObjectCount)", color: info.backgroundInfo.estimatedObjectCount > 2 ? .orange : nil)
                Divider().padding(.leading, 48)
                
                detailRow(icon: "exclamationmark.triangle", label: "Impacts Accuracy", value: info.backgroundInfo.impactsAccuracy ? "Yes" : "No", color: info.backgroundInfo.impactsAccuracy ? .red : .green)
            }
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .padding(.horizontal)
        }
    }
    
    // MARK: - Performance Section
    
    private var performanceSection: some View {
        VStack(spacing: 20) {
            sectionHeader("⚡ Performance Timing")
            
            VStack(spacing: 16) {
                // Overall stats
                HStack(spacing: 20) {
                    statCard(title: "Total Latency", value: String(format: "%.1fms", info.performanceTiming.totalLatencyMs), subtitle: info.performanceTiming.performanceGrade, color: performanceColor)
                    
                    statCard(title: "Est. FPS", value: "\(info.performanceTiming.fpsEstimate)", subtitle: info.performanceTiming.isRealTime ? "Real-time" : "Slow", color: info.performanceTiming.isRealTime ? .green : .orange)
                }
                .padding(.horizontal)
                
                // Timing breakdown
                VStack(spacing: 0) {
                    timingRow(label: "Face Detection", ms: info.performanceTiming.faceDetectionMs)
                    Divider().padding(.leading, 16)
                    timingRow(label: "Landmark Detection", ms: info.performanceTiming.landmarkDetectionMs)
                    Divider().padding(.leading, 16)
                    timingRow(label: "Color Sampling", ms: info.performanceTiming.colorSamplingMs)
                    Divider().padding(.leading, 16)
                    timingRow(label: "Lab Conversion", ms: info.performanceTiming.labConversionMs)
                    Divider().padding(.leading, 16)
                    timingRow(label: "ML Inference", ms: info.performanceTiming.mlInferenceMs)
                    Divider().padding(.leading, 16)
                    timingRow(label: "Lighting Analysis", ms: info.performanceTiming.lightingAnalysisMs)
                    Divider().padding(.leading, 16)
                    timingRow(label: "Shadow Analysis", ms: info.performanceTiming.shadowAnalysisMs)
                    Divider().padding(.leading, 16)
                    timingRow(label: "Background Analysis", ms: info.performanceTiming.backgroundAnalysisMs)
                }
                .background(Color(.systemGray6))
                .cornerRadius(12)
                .padding(.horizontal)
            }
            
            // Timestamp
            sectionHeader("🕐 Capture Info")
            
            VStack(spacing: 0) {
                detailRow(icon: "calendar", label: "Timestamp", value: DateFormatter.localizedString(from: info.timestamp, dateStyle: .short, timeStyle: .medium), color: nil)
            }
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .padding(.horizontal)
        }
    }
    
    private var lightingColor: Color {
        switch info.lightingCondition {
        case .veryLow: return .red
        case .low: return .orange
        case .normal: return .green
        case .bright: return .yellow
        case .veryBright: return .red
        }
    }
    
    private var performanceColor: Color {
        switch info.performanceTiming.totalLatencyMs {
        case 0..<50: return .green
        case 50..<100: return .blue
        case 100..<200: return .orange
        default: return .red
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
    
    private func detailRow(icon: String, label: String, value: String, color: Color?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .frame(width: 24)
                .foregroundColor(.secondary)
            
            Text(label)
                .font(.system(size: 13, weight: .medium))
            
            Spacer()
            
            Text(value)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(color ?? .primary)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
    }
    
    private func timingRow(label: String, ms: Double) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(.primary)
            
            Spacer()
            
            // Progress bar
            GeometryReader { geo in
                let maxWidth = geo.size.width
                let barWidth = min(CGFloat(ms / 100.0) * maxWidth, maxWidth)
                
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(.systemGray4))
                        .frame(height: 6)
                    
                    Capsule()
                        .fill(ms < 30 ? Color.green : (ms < 80 ? Color.orange : Color.red))
                        .frame(width: max(barWidth, 4), height: 6)
                }
            }
            .frame(width: 80, height: 6)
            
            Text(String(format: "%.1fms", ms))
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 60, alignment: .trailing)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
    }
    
    private func statCard(title: String, value: String, subtitle: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.title2)
                .fontWeight(.bold)
                .foregroundColor(color)
            Text(subtitle)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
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
        confidence: 0.91,
        leftCheekPolygon: nil,
        rightCheekPolygon: nil,
        usedLandmarkCheeks: false))
}
#endif