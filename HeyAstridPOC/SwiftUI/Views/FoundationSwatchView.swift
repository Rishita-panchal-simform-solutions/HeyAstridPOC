//  FoundationSwatchView.swift
//  HeyAstridPOC
//
//  Live foundation shade swatches drawn as horizontal bands on the forearm.
//  Uses Vision (hand pose + body pose) to locate wrist → elbow region,
//  then renders semi-transparent colour bands – one per shade – directly
//  on top of the camera feed, matching the design in the product brief.
//

import SwiftUI
import AVFoundation
import Vision

// MARK: - Foundation Shade Model

struct FoundationShade: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let color: Color

    static let catalogue: [FoundationShade] = [
        FoundationShade(name: "PEANUT",     color: Color(hex: "#C68642")),
        FoundationShade(name: "MOCHACCINO", color: Color(hex: "#A0522D")),
        FoundationShade(name: "ALMOND",     color: Color(hex: "#D2906A")),
        FoundationShade(name: "TORTILLA",   color: Color(hex: "#E8B88A")),
        FoundationShade(name: "CINNAMON",   color: Color(hex: "#8B4513")),
        FoundationShade(name: "ESPRESSO",   color: Color(hex: "#4A2810")),
        FoundationShade(name: "ROSE PETAL", color: Color(hex: "#E8A0A0")),
        FoundationShade(name: "NUDE BEIGE", color: Color(hex: "#F5D5B0")),
    ]
}

// MARK: - Arm Detection Result

struct ArmPoints {
    /// Normalised (0–1, Vision coordinates) positions
    let wrist: CGPoint
    let elbow: CGPoint
}

// MARK: - Camera + Vision Manager

final class ArmSwatchCameraManager: NSObject, ObservableObject,
                                     AVCaptureVideoDataOutputSampleBufferDelegate {

    // Published state
    @Published var armPoints: ArmPoints? = nil
    @Published var handDetected: Bool = false

    // AVFoundation
    let session = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "arm.swatch.session")

    // Vision
    private let handRequest  = VNDetectHumanHandPoseRequest()
    private let bodyRequest  = VNDetectHumanBodyPoseRequest()

    override init() {
        super.init()
        handRequest.maximumHandCount = 1
        configureSession()
    }

    // MARK: - Session Setup

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                    for: .video,
                                                    position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }
        session.addInput(input)

        videoOutput.setSampleBufferDelegate(self, queue: sessionQueue)
        videoOutput.alwaysDiscardsLateVideoFrames = true
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        // Portrait orientation
        if let connection = videoOutput.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
        }

        session.commitConfiguration()
    }

    func start() {
        sessionQueue.async { [weak self] in
            guard let self, !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    // MARK: - Sample Buffer Delegate

    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        runVision(on: pixelBuffer)
    }

    // MARK: - Vision

    private func runVision(on pixelBuffer: CVPixelBuffer) {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer,
                                             orientation: .up,
                                             options: [:])

        // Run both requests together
        try? handler.perform([handRequest, bodyRequest])

        let wristPoint = extractWrist()
        let elbowPoint = extractElbow()
        let detected   = wristPoint != nil

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.handDetected = detected
            if let w = wristPoint, let e = elbowPoint {
                self.armPoints = ArmPoints(wrist: w, elbow: e)
            } else if let w = wristPoint {
                // Fallback: estimate elbow 25% further up the arm from wrist
                let estimated = CGPoint(x: w.x, y: min(1.0, w.y + 0.28))
                self.armPoints = ArmPoints(wrist: w, elbow: estimated)
            } else {
                self.armPoints = nil
            }
        }
    }

    private func extractWrist() -> CGPoint? {
        guard let obs = handRequest.results?.first else { return nil }
        guard let pt  = try? obs.recognizedPoint(.wrist),
              pt.confidence > 0.3 else { return nil }
        return pt.location   // Vision coords: (0,0) bottom-left, (1,1) top-right
    }

    private func extractElbow() -> CGPoint? {
        guard let obs = bodyRequest.results?.first else { return nil }
        // Try both left and right elbow; pick the one visible with higher confidence
        let joints: [VNHumanBodyPoseObservation.JointName] = [.leftElbow, .rightElbow]
        return joints.compactMap { joint -> (CGPoint, Float)? in
            guard let pt = try? obs.recognizedPoint(joint),
                  pt.confidence > 0.2 else { return nil }
            return (pt.location, pt.confidence)
        }
        .max(by: { $0.1 < $1.1 })
        .map { $0.0 }
    }
}

// MARK: - Camera Preview (AVFoundation)

struct ArmCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

// MARK: - Main View

struct FoundationSwatchView: View {

    @StateObject private var camera  = ArmSwatchCameraManager()
    @Environment(\.dismiss) private var dismiss

    @State private var selectedShade: FoundationShade? = FoundationShade.catalogue[4] // CINNAMON

    private let shades = FoundationShade.catalogue

    var body: some View {
        ZStack {
            // ── 1. Camera feed ──────────────────────────────────────────
            ArmCameraPreview(session: camera.session)
                .ignoresSafeArea()

            // ── 2. Arm swatch overlay ────────────────────────────────────
            GeometryReader { geo in
                if let arm = camera.armPoints {
                    ArmSwatchOverlay(
                        armPoints: arm,
                        shades: shades,
                        selectedShade: selectedShade,
                        size: geo.size
                    )
                }
            }
            .ignoresSafeArea()

            // ── 3. UI chrome ─────────────────────────────────────────────
            VStack(spacing: 0) {
                topBar
                Spacer()
                selectedShadeLabel
                bottomCarousel
            }
        }
        .preferredColorScheme(.dark)
        .onAppear  { camera.start() }
        .onDisappear { camera.stop() }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white, .white.opacity(0.25))
            }

            Spacer()

            // Detection indicator
            HStack(spacing: 6) {
                Circle()
                    .fill(camera.handDetected ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(camera.handDetected ? "Hand Detected" : "Show your arm")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Color.black.opacity(0.55))
            .clipShape(Capsule())

            Spacer()

            // Placeholder to balance HStack
            Image(systemName: "xmark.circle.fill")
                .font(.title2)
                .opacity(0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(
            LinearGradient(colors: [.black.opacity(0.55), .clear],
                           startPoint: .top, endPoint: .bottom)
        )
    }

    // MARK: - Selected Shade Label (above carousel)

    private var selectedShadeLabel: some View {
        Group {
            if let shade = selectedShade {
                Text("Shade: \(shade.name.capitalized)")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 4, y: 2)
                    .padding(.bottom, 12)
                    .transition(.opacity)
            }
        }
    }

    // MARK: - Bottom Carousel

    private var bottomCarousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(shades) { shade in
                    VStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(shade.color)
                                .frame(width: 48, height: 48)
                                .overlay(
                                    Circle()
                                        .strokeBorder(
                                            shade == selectedShade
                                                ? Color.white : Color.clear,
                                            lineWidth: 3
                                        )
                                )
                                .shadow(color: .black.opacity(0.3), radius: 4, y: 2)

                            if shade == selectedShade {
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.5), lineWidth: 6)
                                    .frame(width: 48, height: 48)
                            }
                        }
                        Text(shade.name.capitalized
                            .components(separatedBy: " ")
                            .first ?? shade.name)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .onTapGesture {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            selectedShade = shade == selectedShade ? nil : shade
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .background(Color.black.opacity(0.55))
    }
}

// MARK: - Arm Swatch Overlay

private struct ArmSwatchOverlay: View {
    let armPoints: ArmPoints
    let shades: [FoundationShade]
    let selectedShade: FoundationShade?
    let size: CGSize

    var body: some View {
        Canvas { ctx, canvasSize in
            let wrist  = visionToScreen(armPoints.wrist,  size: canvasSize)
            let elbow  = visionToScreen(armPoints.elbow,  size: canvasSize)

            // Arm direction vector
            let armVec   = CGVector(dx: elbow.x - wrist.x, dy: elbow.y - wrist.y)
            let armLen   = sqrt(armVec.dx * armVec.dx + armVec.dy * armVec.dy)
            guard armLen > 10 else { return }

            // Perpendicular (band width direction)
            let perpUnit = CGVector(dx: -armVec.dy / armLen, dy: armVec.dx / armLen)
            let bandHalfWidth: CGFloat = 52

            let count  = CGFloat(shades.count)
            let step   = armLen / count

            for (i, shade) in shades.enumerated() {
                let t0 = CGFloat(i)     / count
                let t1 = CGFloat(i + 1) / count

                let p0 = CGPoint(x: wrist.x + armVec.dx * t0,
                                 y: wrist.y + armVec.dy * t0)
                let p1 = CGPoint(x: wrist.x + armVec.dx * t1,
                                 y: wrist.y + armVec.dy * t1)

                // Four corners of the band parallelogram
                let tl = CGPoint(x: p0.x + perpUnit.dx * bandHalfWidth,
                                 y: p0.y + perpUnit.dy * bandHalfWidth)
                let tr = CGPoint(x: p0.x - perpUnit.dx * bandHalfWidth,
                                 y: p0.y - perpUnit.dy * bandHalfWidth)
                let br = CGPoint(x: p1.x - perpUnit.dx * bandHalfWidth,
                                 y: p1.y - perpUnit.dy * bandHalfWidth)
                let bl = CGPoint(x: p1.x + perpUnit.dx * bandHalfWidth,
                                 y: p1.y + perpUnit.dy * bandHalfWidth)

                // Fill band
                var path = Path()
                path.move(to: tl)
                path.addLine(to: tr)
                path.addLine(to: br)
                path.addLine(to: bl)
                path.closeSubpath()

                ctx.fill(path, with: .color(shade.color.opacity(0.72)))

                // Highlight selected shade with pink border
                if shade == selectedShade {
                    ctx.stroke(path,
                               with: .color(Color(red: 1, green: 0.3, blue: 0.5)),
                               lineWidth: 3)
                }

                // Shade name label — left side of band
                let midT    = (t0 + t1) / 2
                let midPt   = CGPoint(x: wrist.x + armVec.dx * midT,
                                      y: wrist.y + armVec.dy * midT)
                let labelPt = CGPoint(x: midPt.x + perpUnit.dx * (bandHalfWidth + 8),
                                      y: midPt.y + perpUnit.dy * (bandHalfWidth + 8))

                // Draw dotted line from label to band edge
                let edgePt = CGPoint(x: midPt.x + perpUnit.dx * bandHalfWidth,
                                     y: midPt.y + perpUnit.dy * bandHalfWidth)
                var linePath = Path()
                linePath.move(to: labelPt)
                linePath.addLine(to: edgePt)
                ctx.stroke(linePath,
                           with: .color(.white.opacity(0.6)),
                           style: StrokeStyle(lineWidth: 0.7, dash: [3, 3]))

                // Text resolved via UIKit for Canvas
                let text = Text(shade.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)

                ctx.draw(text,
                         at: CGPoint(x: labelPt.x - 40, y: labelPt.y),
                         anchor: .trailing)
            }
        }
        .allowsHitTesting(false)
    }

    /// Converts Vision normalised point (origin bottom-left) → screen point (origin top-left).
    private func visionToScreen(_ pt: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: pt.x * size.width,
                y: (1 - pt.y) * size.height)
    }
}

// Note: Color(hex:) is defined in ShadeCarouselView.swift and shared across the module.

// MARK: - Preview

#Preview {
    FoundationSwatchView()
}
