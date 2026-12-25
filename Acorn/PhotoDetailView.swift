import AVFoundation
import SwiftUI
import UIKit

/// Shows a single photo that eases out from its thumbnail in the grid to the edges of the screen,
/// keeping its aspect ratio, over a solid black backdrop. Photos taken today can be retaken.
struct PhotoDetailView: View {
    let photo: Photo
    let store: PhotoStore
    /// On-screen frames of the grid thumbnails (global coordinates), keyed by photo ID.
    let thumbnailFrames: [Photo.ID: CGRect]
    /// Called when the displayed photo changes (after a retake).
    let onSelect: (Photo) -> Void
    /// Called once the collapse animation has finished.
    let onClose: () -> Void

    /// Whether the photo is at full size (true) or sitting on its thumbnail (false).
    @State private var isExpanded = false
    /// The full-resolution image, loaded from disk after the view appears.
    @State private var fullImage: UIImage?
    @State private var isShowingCamera = false
    @State private var isConfirmingRemove = false
    /// Set while the photo fades out after being removed.
    @State private var isRemoving = false

    private let isCameraAvailable = AVCaptureDevice.default(for: .video) != nil
    private let animation = Animation.easeInOut(duration: 0.4)
    /// Corner rounding of the photo at full size.
    private static let expandedCornerRadius: CGFloat = 20

    /// Retaking is only allowed on the same calendar day the photo was taken.
    private var canRetake: Bool {
        Calendar.current.isDateInToday(photo.createdAt)
    }

    var body: some View {
        GeometryReader { proxy in
            let container = proxy.frame(in: .global)
            let expandedRect = Self.aspectFitRect(for: photo.thumbnail.size, in: proxy.size)
            // The thumbnail's frame translated into this view's coordinate space, if it's on screen.
            let sourceRect = thumbnailFrames[photo.id]?.offsetBy(dx: -container.minX, dy: -container.minY)
            // If the thumbnail isn't visible (e.g. scrolled away), fade in place instead.
            let rect = isExpanded ? expandedRect : (sourceRect ?? expandedRect)

            ZStack {
                Color.black
                    // Fully opaque once open, so the screen behind the photo is hidden.
                    .opacity(isExpanded ? 1 : 0)
                    // Tapping the backdrop (outside the photo) sends the photo back to the grid.
                    .contentShape(.rect)
                    .onTapGesture { close() }
                    // VoiceOver users close with the Close button instead.
                    .accessibilityHidden(true)

                // Fill-and-clip inside an animated frame: at the thumbnail it's a cropped square,
                // and at full size the frame matches the photo's aspect ratio so nothing is cropped.
                Image(uiImage: fullImage ?? photo.thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: rect.width, height: rect.height)
                    // Starts with the grid thumbnail's small rounded corners and grows to larger ones,
                    // matching the project cards, as it expands.
                    .clipShape(.rect(cornerRadius: isExpanded ? Self.expandedCornerRadius : PhotoThumbnail.cornerRadius))
                    .position(x: rect.midX, y: rect.midY)
                    .opacity(isExpanded || sourceRect != nil ? 1 : 0)
                    .accessibilityLabel(Text("Photo from \(photo.createdAt.formatted(date: .abbreviated, time: .shortened))"))
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            topBar
                .opacity(isExpanded ? 1 : 0)
        }
        .overlay(alignment: .bottom) {
            bottomButtons
                .opacity(isExpanded ? 1 : 0)
        }
        // Fades everything out when the photo is removed (there's no thumbnail to return to).
        .opacity(isRemoving ? 0 : 1)
        .alert("Remove Photo?", isPresented: $isConfirmingRemove) {
            Button("Yes", role: .destructive) {
                removePhoto()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This photo will be permanently deleted and cannot be recovered.")
        }
        .onAppear {
            withAnimation(animation) { isExpanded = true }
        }
        .fullScreenCover(isPresented: $isShowingCamera) {
            // Overlay the most recent *other* photo in the same project, since this one is being replaced.
            CameraView(
                previousPhoto: store.photos.first { $0.id != photo.id && $0.projectID == photo.projectID },
                loadImageData: { await store.imageData(for: $0) }
            ) { image in
                Task { await retake(with: image) }
            }
        }
        // Re-runs whenever the displayed photo changes (e.g. after a retake).
        .task(id: photo.id) {
            fullImage = nil
            let data = await store.imageData(for: photo.id)
            fullImage = await Task.detached(priority: .userInitiated) {
                // Decode off the main thread so the animation stays smooth.
                data.flatMap { UIImage(data: $0)?.preparingForDisplay() }
            }.value
        }
    }

    /// Close button and the date.
    private var topBar: some View {
        HStack {
            Button("Close", systemImage: "xmark") {
                close()
            }
            .labelStyle(.iconOnly)
            .glassButtonStyleIfAvailable()
            .buttonBorderShape(.circle)

            Spacer()

            // Day of the week on its own line above the date and time, e.g.
            // "Thursday" / "Dec 24, 2026 at 4:32 PM" (wording follows the user's locale).
            VStack(spacing: 2) {
                Text(photo.createdAt.formatted(.dateTime.weekday(.wide)))
                Text(photo.createdAt.formatted(date: .abbreviated, time: .shortened))
            }
            .accessibilityElement(children: .combine)
            .font(.headline)
            .foregroundStyle(.white)
            .shadow(radius: 4)

            Spacer()

            // Invisible twin of the Close button so the date stays centered.
            Button("Close", systemImage: "xmark") {}
                .labelStyle(.iconOnly)
                .glassButtonStyleIfAvailable()
                .buttonBorderShape(.circle)
                .hidden()
        }
        .padding(.horizontal)
    }

    /// Retake (today's photos only) stacked above Remove.
    private var bottomButtons: some View {
        VStack(spacing: 12) {
            if canRetake {
                Button("Retake", systemImage: "arrow.counterclockwise") {
                    isShowingCamera = true
                }
                .glassButtonStyleIfAvailable()
                #if !targetEnvironment(simulator)
                .disabled(!isCameraAvailable)
                #endif
            }

            Button("Remove", systemImage: "trash", role: .destructive) {
                isConfirmingRemove = true
            }
            .glassButtonStyleIfAvailable()
        }
        .padding(.bottom)
    }

    /// Eases the photo back into its thumbnail, then removes the view.
    private func close() {
        // Ignore repeat taps while already collapsing.
        guard isExpanded else { return }
        withAnimation(animation) {
            isExpanded = false
        } completion: {
            onClose()
        }
    }

    /// Fades the detail view out, then deletes the photo and dismisses.
    private func removePhoto() {
        guard !isRemoving else { return }
        withAnimation(animation) {
            isRemoving = true
        } completion: {
            store.remove(photo)
            onClose()
        }
    }

    /// Replaces the current photo with `image` and shows the new one.
    private func retake(with image: UIImage) async {
        if let newPhoto = await store.replace(photo, with: image) {
            onSelect(newPhoto)
        }
    }

    /// The largest rect with `imageSize`'s aspect ratio that fits in `bounds`, centered.
    private static func aspectFitRect(for imageSize: CGSize, in bounds: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return CGRect(origin: .zero, size: bounds) }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }
}
