import AVFoundation
import SwiftUI
import UIKit

/// Full-screen camera with the previous photo overlaid faintly on the live preview,
/// so each day's photo can be lined up with the last one.
struct CameraView: View {
    /// The photo to show as a faint guide, if any.
    let previousPhoto: Photo?
    /// Loads a photo's full-size JPEG data (used to show the previous photo sharply).
    var loadImageData: (Photo.ID) async -> Data? = { _ in nil }
    /// Called with the captured image; the view dismisses itself afterwards.
    let onCapture: (UIImage) -> Void

    /// Opacity of the previous-photo guide over the live preview.
    private let overlayOpacity = 0.3

    @Environment(\.dismiss) private var dismiss

    @State private var camera = CameraController()
    @State private var position = AVCaptureDevice.Position.back
    /// Bumped after the session starts or switches so the preview re-applies its orientation.
    @State private var configurationID = 0
    @State private var isAuthorized = true
    @State private var isCapturing = false
    /// Full-resolution previous photo (the thumbnail is shown until it loads).
    @State private var previousImage: UIImage?
    /// Brief white flash when the shutter fires.
    @State private var isFlashing = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel", systemImage: "xmark") {
                    dismiss()
                }
                .labelStyle(.iconOnly)
                .glassButtonStyleIfAvailable()
                .buttonBorderShape(.circle)
                Spacer()
            }
            .padding(.horizontal)

            Spacer(minLength: 0)

            // The preview and guide share this exact 3:4 frame, matching the captured photo,
            // so the overlay lines up with what will be saved.
            Color.clear
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay { preview }
                .overlay { previousPhotoGuide }
                .overlay {
                    Color.white.opacity(isFlashing ? 0.8 : 0)
                }
                .overlay {
                    if !isAuthorized {
                        ContentUnavailableView(
                            "Camera Access Needed",
                            systemImage: "camera.fill",
                            description: Text("Allow camera access for Acorn in Settings to take photos.")
                        )
                        .foregroundStyle(.white)
                    }
                }
                .clipped()

            Spacer(minLength: 0)

            controls
                .padding(.vertical, 24)
        }
        .background(.black)
        .statusBarHidden()
        .task {
            await startCamera()
        }
        .task {
            await loadPreviousImage()
        }
        .onDisappear {
            camera.stop()
        }
    }

    // MARK: - Pieces

    @ViewBuilder
    private var preview: some View {
        #if targetEnvironment(simulator)
        // The simulator has no camera; show a stand-in so the guide overlay can still be seen.
        Color(white: 0.25)
            .overlay {
                Text("Simulator Camera")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.6))
            }
        #else
        CameraPreview(session: camera.session, configurationID: configurationID)
        #endif
    }

    @ViewBuilder
    private var previousPhotoGuide: some View {
        if let image = previousImage ?? previousPhoto?.thumbnail {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                // The front camera's preview is mirrored, so mirror the guide too; that way lining up
                // with it produces a photo that matches the previous one.
                .scaleEffect(x: position == .front ? -1 : 1, y: 1)
                .opacity(overlayOpacity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var controls: some View {
        HStack {
            // Empty space the same width as the flip button keeps the shutter centered.
            Color.clear
                .frame(width: 52, height: 52)

            Spacer()

            Button {
                Task { await capture() }
            } label: {
                Circle()
                    .fill(.white)
                    .frame(width: 64, height: 64)
                    .padding(6)
                    .overlay {
                        Circle().stroke(.white, lineWidth: 4)
                    }
            }
            .buttonStyle(.plain)
            .disabled(isCapturing || !isAuthorized)
            .accessibilityLabel("Take Photo")

            Spacer()

            Button("Switch Camera", systemImage: "arrow.trianglehead.2.clockwise.rotate.90.camera") {
                Task { await flipCamera() }
            }
            .labelStyle(.iconOnly)
            .font(.title3)
            .frame(width: 52, height: 52)
            .glassButtonStyleIfAvailable()
            .buttonBorderShape(.circle)
            .disabled(isCapturing || !isAuthorized)
        }
        .padding(.horizontal, 32)
    }

    // MARK: - Actions

    private func startCamera() async {
        #if !targetEnvironment(simulator)
        isAuthorized = await CameraController.requestAccess()
        guard isAuthorized else { return }
        await camera.start(position: position)
        configurationID += 1
        #endif
    }

    private func flipCamera() async {
        position = position == .back ? .front : .back
        #if !targetEnvironment(simulator)
        await camera.switchCamera(to: position)
        configurationID += 1
        #endif
    }

    private func capture() async {
        isCapturing = true
        defer { isCapturing = false }

        // Quick shutter flash.
        withAnimation(.easeOut(duration: 0.08)) { isFlashing = true }
        withAnimation(.easeIn(duration: 0.25).delay(0.08)) { isFlashing = false }

        #if targetEnvironment(simulator)
        let image: UIImage? = .simulatorPlaceholder()
        #else
        let image = await camera.capturePhoto()
        #endif

        if let image {
            onCapture(image)
            dismiss()
        }
    }

    private func loadPreviousImage() async {
        guard let id = previousPhoto?.id, let data = await loadImageData(id) else { return }
        previousImage = await Task.detached(priority: .userInitiated) {
            UIImage(data: data)?.preparingForDisplay()
        }.value
    }
}

#Preview {
    // A stand-in "previous photo" so the guide overlay is visible in the preview.
    let sample = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400)).image { context in
        UIColor.systemOrange.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 300, height: 400))
        UIColor.white.setFill()
        context.cgContext.fillEllipse(in: CGRect(x: 100, y: 80, width: 100, height: 130))
    }
    CameraView(
        previousPhoto: Photo(id: UUID(), createdAt: .now, thumbnail: sample, projectID: nil)
    ) { _ in }
}
