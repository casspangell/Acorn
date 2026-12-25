import AVFoundation
import SwiftUI
import UIKit

/// Runs an `AVCaptureSession` for portrait photos and captures stills.
///
/// All session work happens on a private serial queue (as AVFoundation recommends), which is
/// why the class is `@unchecked Sendable`: its mutable state is only touched on `queue`.
nonisolated final class CameraController: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()

    private let photoOutput = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "Acorn.camera.session")
    private var currentInput: AVCaptureDeviceInput?
    private var captureContinuation: CheckedContinuation<UIImage?, Never>?

    /// Rotation that produces upright portrait photos and preview.
    static let portraitRotationAngle: CGFloat = 90

    /// Asks for camera permission if needed. Returns whether access is granted.
    static func requestAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .video)
        default: false
        }
    }

    /// Configures the session for the camera at `position` and starts it running.
    func start(position: AVCaptureDevice.Position) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                self.configure(position: position)
                if !self.session.isRunning {
                    self.session.startRunning()
                }
                continuation.resume()
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    /// Switches to the camera at `position` while the session keeps running.
    func switchCamera(to position: AVCaptureDevice.Position) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                self.configure(position: position)
                continuation.resume()
            }
        }
    }

    /// Captures a still photo. Returns `nil` if capture fails.
    func capturePhoto() async -> UIImage? {
        await withCheckedContinuation { continuation in
            queue.async {
                // Only one capture at a time.
                guard self.captureContinuation == nil, self.session.isRunning else {
                    continuation.resume(returning: nil)
                    return
                }
                self.captureContinuation = continuation
                self.photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }

    // MARK: - Session configuration (on `queue`)

    /// Finds the camera at `position`, falling back to any available camera.
    ///
    /// The fallback matters when running as "Designed for iPad" on a Mac, where the only
    /// camera is the Mac's built-in or external webcam rather than a front/back wide-angle camera.
    private static func device(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
            ?? AVCaptureDevice.default(for: .video)
    }

    private func configure(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .photo

        guard let device = Self.device(for: position),
              let newInput = try? AVCaptureDeviceInput(device: device) else { return }

        if let currentInput {
            session.removeInput(currentInput)
        }
        if session.canAddInput(newInput) {
            session.addInput(newInput)
            currentInput = newInput
        } else if let currentInput {
            // Couldn't switch; restore the previous camera.
            session.addInput(currentInput)
        }

        if !session.outputs.contains(photoOutput), session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }

        // Upright portrait photos.
        if let connection = photoOutput.connection(with: .video),
           connection.isVideoRotationAngleSupported(Self.portraitRotationAngle) {
            connection.videoRotationAngle = Self.portraitRotationAngle
        }
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = photo.fileDataRepresentation().flatMap(UIImage.init(data:))
        queue.async {
            self.captureContinuation?.resume(returning: image)
            self.captureContinuation = nil
        }
    }
}

/// Shows the live camera feed for a capture session, filling its frame.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    /// Change this after the session starts or switches cameras so the preview re-applies its rotation.
    var configurationID = 0

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        // Fill a 3:4 frame exactly, matching the 4:3 (rotated to portrait) photos the session captures.
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.applyPortraitRotation()
    }

    /// A view backed directly by an `AVCaptureVideoPreviewLayer`.
    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        var previewLayer: AVCaptureVideoPreviewLayer {
            // Safe: `layerClass` guarantees the layer type.
            layer as! AVCaptureVideoPreviewLayer
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            applyPortraitRotation()
        }

        /// Keeps the preview upright in portrait (the connection appears once the session has an input).
        func applyPortraitRotation() {
            if let connection = previewLayer.connection,
               connection.isVideoRotationAngleSupported(CameraController.portraitRotationAngle),
               connection.videoRotationAngle != CameraController.portraitRotationAngle {
                connection.videoRotationAngle = CameraController.portraitRotationAngle
            }
        }
    }
}
