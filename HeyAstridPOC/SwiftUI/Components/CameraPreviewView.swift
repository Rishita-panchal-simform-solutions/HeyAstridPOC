//  CameraPreviewView.swift
//  HeyAstridPOC
//
//  Created by Rishita Panchal on 11/05/26.
//

import SwiftUI
import AVFoundation
import CoreVideo

// MARK: - UIKit Camera Preview Layer

final class CameraPreviewLayer: UIView {
    var previewLayer: AVCaptureVideoPreviewLayer?

    override func layoutSubviews() {
        super.layoutSubviews()
        previewLayer?.frame = bounds
    }
}

// MARK: - SwiftUI Camera Preview View

/// Wraps `AVCaptureSession` in a SwiftUI view.
/// Uses the front camera by default to support the face AR use-case.
struct CameraPreviewView: UIViewRepresentable {

    let session: AVCaptureSession

    func makeUIView(context: Context) -> CameraPreviewLayer {
        let view = CameraPreviewLayer()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        view.previewLayer = layer
        return view
    }

    func updateUIView(_ uiView: CameraPreviewLayer, context: Context) {
        uiView.previewLayer?.frame = uiView.bounds
    }
}

// MARK: - Frame Delegate

/// Receives raw camera frames and stores the latest pixel buffer.
/// This is NOT on MainActor — AVFoundation calls it on a private queue.
final class FrameDelegate: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Latest frame from the camera. Access on any thread — protected by a lock.
    private let lock = NSLock()
    private var _latestPixelBuffer: CVPixelBuffer?

    var latestPixelBuffer: CVPixelBuffer? {
        lock.lock(); defer { lock.unlock() }
        return _latestPixelBuffer
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lock.lock()
        _latestPixelBuffer = pixelBuffer
        lock.unlock()
    }
}

// MARK: - Camera Session Manager

/// Manages the `AVCaptureSession` lifecycle.
/// Exposes `latestPixelBuffer` so the analyser can read the current frame.
@MainActor
final class CameraSessionManager: ObservableObject {

    let session = AVCaptureSession()

    @Published var isRunning = false
    @Published var permissionDenied = false

    /// Access the most recent camera frame via this delegate.
    let frameDelegate = FrameDelegate()
    private let frameQueue = DispatchQueue(label: "com.heyastrid.cameraFrameQueue",
                                           qos: .userInitiated)

    // MARK: - Start / Stop

    func start() {
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            await self.configureAndStart()
        }
    }

    func stop() {
        Task.detached(priority: .background) { [weak self] in
            self?.session.stopRunning()
            await MainActor.run { self?.isRunning = false }
        }
    }

    // MARK: - Private

    private func configureAndStart() async {
        // Check permission
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .denied, .restricted:
            await MainActor.run { permissionDenied = true }
            return
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if !granted {
                await MainActor.run { permissionDenied = true }
                return
            }
        default:
            break
        }

        // Configure session (only once)
        guard session.inputs.isEmpty else {
            session.startRunning()
            await MainActor.run { isRunning = true }
            return
        }

        session.beginConfiguration()
        session.sessionPreset = .high

        // Front camera input
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
        }

        // Video frame output → FrameDelegate
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(frameDelegate, queue: frameQueue)
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        session.commitConfiguration()
        session.startRunning()
        await MainActor.run { isRunning = true }
    }
}