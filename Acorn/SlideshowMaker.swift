import AVFoundation
import CoreImage
import ImageIO
import UIKit

/// Builds a video from a sequence of photos, showing each photo for a fixed duration
/// and cross-fading between consecutive photos.
nonisolated enum SlideshowMaker {
    /// How long each photo occupies in the video, including the fade into the next one.
    static let secondsPerPhoto: Double = 2
    /// Length of the cross-fade between two photos. Each photo is shown on its own for
    /// `secondsPerPhoto - fadeSeconds`, then fades into the next.
    static let fadeSeconds: Double = 1
    /// Frame rate used for the cross-fade frames.
    static let fadeFramesPerSecond: Double = 30
    /// Output video dimensions (portrait 3:4, matching the camera's default aspect ratio).
    /// Photos with a different shape are center-cropped to fill this frame.
    static let videoSize = CGSize(width: 1080, height: 1440)

    /// High timescale so fractional fade timestamps are represented exactly.
    private static let timescale: CMTimeScale = 600

    enum MakerError: LocalizedError {
        case noPhotos
        case couldNotCreatePixelBuffer
        case writingFailed(Error?)

        var errorDescription: String? {
            switch self {
            case .noPhotos: "There are no photos to make a video from."
            case .couldNotCreatePixelBuffer: "Couldn't prepare a video frame."
            case .writingFailed(let error): error?.localizedDescription ?? "Couldn't write the video."
            }
        }
    }

    /// Writes a temporary MP4 where each photo (in order) is shown for `secondsPerPhoto`,
    /// with the last `fadeSeconds` of each photo cross-fading into the next.
    ///
    /// - Parameters:
    ///   - photoCount: How many photos the video contains.
    ///   - imageData: Loads the JPEG data for the photo at an index. Called one photo ahead of
    ///     the one being encoded, so only a couple of full-size photos are in memory at a time.
    static func makeVideo(
        photoCount: Int,
        imageData: @escaping @Sendable (Int) async -> Data?
    ) async throws -> URL {
        guard photoCount > 0 else { throw MakerError.noPhotos }

        let outputURL = URL.temporaryDirectory.appending(path: "Acorn-\(UUID().uuidString).mp4")
        let width = Int(videoSize.width)
        let height = Int(videoSize.height)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                // GPU-shareable buffers so Core Image can render straight into them.
                kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
            ]
        )
        writer.add(input)

        guard writer.startWriting() else { throw MakerError.writingFailed(writer.error) }
        writer.startSession(atSourceTime: .zero)

        /// Waits for the writer, then renders `image` (on the GPU) and appends it at `seconds`.
        func appendFrame(_ image: CIImage, at seconds: Double) async throws {
            let buffer = try makePixelBuffer(image, pool: adaptor.pixelBufferPool)
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(10))
            }
            let time = CMTime(seconds: seconds, preferredTimescale: timescale)
            guard adaptor.append(buffer, withPresentationTime: time) else {
                writer.cancelWriting()
                throw MakerError.writingFailed(writer.error)
            }
        }

        let fadeFrameCount = Int((fadeSeconds * fadeFramesPerSecond).rounded())
        var previous: CIImage?
        /// Photos actually written (any that fail to load are skipped).
        var writtenCount = 0

        // Decode the next photo in the background while the current one is being encoded.
        func load(_ index: Int) -> Task<CGImage?, Never> {
            Task.detached(priority: .userInitiated) {
                guard let data = await imageData(index) else { return nil }
                return loadDownsampledImage(from: data)
            }
        }
        var nextLoad: Task<CGImage?, Never>? = load(0)

        for index in 0..<photoCount {
            let loaded = await nextLoad?.value
            nextLoad = index + 1 < photoCount ? load(index + 1) : nil
            guard let loaded else { continue }
            let current = aspectFill(CIImage(cgImage: loaded))

            let slotStart = Double(writtenCount) * secondsPerPhoto

            if let previous {
                // Cross-fade over the final `fadeSeconds` of the previous photo's slot.
                let fadeStart = slotStart - fadeSeconds
                for step in 1..<fadeFrameCount {
                    let progress = CGFloat(step) / CGFloat(fadeFrameCount)
                    let time = fadeStart + Double(step) / fadeFramesPerSecond
                    let blended = current
                        .applyingFilter("CIColorMatrix", parameters: [
                            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: progress),
                        ])
                        .composited(over: previous)
                    try await appendFrame(blended, at: time)
                }
            }

            // The new photo at full opacity; it's held until the next appended frame.
            try await appendFrame(current, at: slotStart)

            previous = current
            writtenCount += 1
        }

        guard writtenCount > 0 else {
            writer.cancelWriting()
            throw MakerError.noPhotos
        }

        input.markAsFinished()
        // Ending the session at the total duration makes the last photo last its full duration too.
        writer.endSession(atSourceTime: CMTime(seconds: Double(writtenCount) * secondsPerPhoto, preferredTimescale: timescale))
        await writer.finishWriting()

        guard writer.status == .completed else { throw MakerError.writingFailed(writer.error) }
        return outputURL
    }

    /// Shared GPU-backed context used to render every frame.
    private static let ciContext = CIContext()
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    /// Decodes a photo's JPEG `data` at just the resolution needed to fill the video frame, upright.
    /// Decoding a downsampled image directly is much faster than decoding the full-size photo and
    /// scaling it afterwards.
    private static func loadDownsampledImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let pixelWidth = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let pixelHeight = properties[kCGImagePropertyPixelHeight] as? CGFloat,
              pixelWidth > 0, pixelHeight > 0 else { return nil }

        // EXIF orientations 5–8 are rotated 90°, so the upright image's width and height are swapped.
        let orientation = properties[kCGImagePropertyOrientation] as? UInt32 ?? 1
        let isRotated = (5...8).contains(orientation)
        let uprightWidth = isRotated ? pixelHeight : pixelWidth
        let uprightHeight = isRotated ? pixelWidth : pixelHeight

        // Smallest size that still covers the whole frame (aspect-fill), never upscaling.
        let scale = min(1, max(videoSize.width / uprightWidth, videoSize.height / uprightHeight))
        let maxPixelSize = (max(uprightWidth, uprightHeight) * scale).rounded(.up)

        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }

    /// Scales `image` aspect-fill to the video's size (centered, cropping any overflow so there
    /// are no black bars), over an opaque black background.
    private static func aspectFill(_ image: CIImage) -> CIImage {
        let extent = image.extent
        let scale = max(videoSize.width / extent.width, videoSize.height / extent.height)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let offsetX = (videoSize.width - scaled.extent.width) / 2 - scaled.extent.minX
        let offsetY = (videoSize.height - scaled.extent.height) / 2 - scaled.extent.minY
        let frame = CGRect(origin: .zero, size: videoSize)
        return scaled
            .transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY))
            .composited(over: CIImage(color: .black))
            .cropped(to: frame)
    }

    /// Renders `image` into a new BGRA pixel buffer.
    private static func makePixelBuffer(_ image: CIImage, pool: CVPixelBufferPool?) throws -> CVPixelBuffer {
        let width = Int(videoSize.width)
        let height = Int(videoSize.height)

        var pixelBuffer: CVPixelBuffer?
        if let pool {
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer)
        } else {
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, [
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            ] as CFDictionary, &pixelBuffer)
        }
        guard let buffer = pixelBuffer else { throw MakerError.couldNotCreatePixelBuffer }

        ciContext.render(image, to: buffer, bounds: CGRect(origin: .zero, size: videoSize), colorSpace: colorSpace)
        return buffer
    }
}
