//
//  DeskCameraMarkerFinder.swift
//  BetterCapture
//

import CAprilTag
import CoreMedia
import CoreVideo
import OSLog
import Synchronization
import VideoToolbox

/// Finds the mat's markers in the phone's frames, which it decodes at half their size.
///
/// The decoder and AprilTag are only touched with their locks held.
nonisolated final class DeskCameraMarkerFinder: Sendable {

    struct Result: Sendable {
        let markers: DeskCameraMarkers
        /// When the picture was taken, on the phone's clock, in seconds
        let time: Double
    }

    private struct Decoder: @unchecked Sendable {
        var session: VTDecompressionSession?
        var format: CMFormatDescription?
        /// Pictures build on each other, so decoding has to begin at a key frame
        var needsKeyFrame = true
        var frameCount = 0
    }

    private struct Picture: @unchecked Sendable {
        let pixels: CVPixelBuffer
        let time: Double
    }

    private struct Tags: @unchecked Sendable {
        let finder: OpaquePointer
    }

    private static let markerIDs = 0...3
    /// False finds score up to about 2, and real markers above 100 in good light, or about 30 in a dim room
    private static let minimumMargin: Float = 10
    /// Markers are looked for in every second frame, so 15 times a second
    private static let frameInterval = 2
    private static let decodedSize = (width: 1920, height: 1080)

    /// The markers of the newest pictures. Pictures are skipped when finding them takes too long.
    let results: AsyncStream<Result>

    private let resultContinuation: AsyncStream<Result>.Continuation
    private let pictureContinuation: AsyncStream<Picture>.Continuation
    private let decoder = Mutex(Decoder())

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BetterCapture",
        category: "DeskCameraMarkerFinder"
    )

    init() {
        (results, resultContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
        let (pictures, pictureContinuation) = AsyncStream.makeStream(
            of: Picture.self, bufferingPolicy: .bufferingNewest(1))
        self.pictureContinuation = pictureContinuation

        Task.detached(priority: .userInitiated) { [resultContinuation] in
            guard let finder = CAprilTagFinderCreate() else { return }
            let tags = Tags(finder: finder)
            for await picture in pictures {
                resultContinuation.yield(Result(
                    markers: Self.markers(in: picture.pixels, with: tags.finder), time: picture.time))
            }
            CAprilTagFinderDestroy(tags.finder)
            resultContinuation.finish()
        }
    }

    /// Takes the next frame. None may be left out, since later ones build on them.
    func add(_ frame: DeskCameraFrame) {
        decoder.withLock { decoder in
            if decoder.format.map({ !CMFormatDescriptionEqual($0, otherFormatDescription: frame.format) }) ?? true {
                start(&decoder, format: frame.format)
            }
            guard let session = decoder.session, frame.isKeyFrame || !decoder.needsKeyFrame,
                  let sampleBuffer = try? frame.sampleBuffer(at: frame.phoneTime) else { return }

            decoder.needsKeyFrame = false
            decoder.frameCount += 1
            let isWanted = decoder.frameCount.isMultiple(of: Self.frameInterval)
            let status = VTDecompressionSessionDecodeFrame(
                session, sampleBuffer: sampleBuffer,
                flags: isWanted ? [._EnableAsynchronousDecompression]
                    : [._EnableAsynchronousDecompression, ._DoNotOutputFrame],
                infoFlagsOut: nil
            ) { [pictureContinuation] _, _, pixels, time, _ in
                guard let pixels else { return }
                pictureContinuation.yield(Picture(pixels: pixels, time: time.seconds))
            }
            if status != noErr {
                logger.error("Failed to decode a frame: \(status)")
                stop(&decoder)
            }
        }
    }

    /// Call when no more frames will come. Ends ``results``.
    func finish() {
        decoder.withLock { stop(&$0) }
        pictureContinuation.finish()
    }

    // MARK: - Private

    private func start(_ decoder: inout Decoder, format: CMFormatDescription) {
        stop(&decoder)
        decoder.format = format
        let status = VTDecompressionSessionCreate(
            allocator: nil, formatDescription: format, decoderSpecification: nil,
            imageBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                kCVPixelBufferWidthKey: Self.decodedSize.width,
                kCVPixelBufferHeightKey: Self.decodedSize.height
            ] as CFDictionary,
            outputCallback: nil, decompressionSessionOut: &decoder.session
        )
        if status != noErr {
            logger.error("Failed to create a decoder: \(status)")
        }
    }

    private func stop(_ decoder: inout Decoder) {
        if let session = decoder.session {
            VTDecompressionSessionWaitForAsynchronousFrames(session)
            VTDecompressionSessionInvalidate(session)
        }
        decoder = Decoder()
    }

    /// Finds the markers in a single picture
    static func markers(in pixels: CVPixelBuffer) -> DeskCameraMarkers {
        guard let finder = CAprilTagFinderCreate() else { return DeskCameraMarkers() }
        defer { CAprilTagFinderDestroy(finder) }
        return markers(in: pixels, with: finder)
    }

    /// - Parameter pixels: A picture whose first plane is its brightness
    static func markers(in pixels: CVPixelBuffer, with finder: OpaquePointer) -> DeskCameraMarkers {
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pixels, 0) else { return DeskCameraMarkers() }

        let width = CVPixelBufferGetWidthOfPlane(pixels, 0)
        let height = CVPixelBufferGetHeightOfPlane(pixels, 0)
        var found = [CAprilTagMarker](repeating: CAprilTagMarker(), count: 32)
        let count = Int(CAprilTagFinderFind(
            finder, base.assumingMemoryBound(to: UInt8.self), Int32(width), Int32(height),
            Int32(CVPixelBufferGetBytesPerRowOfPlane(pixels, 0)), &found, Int32(found.count)))

        let scale = DeskCameraMarkers.pictureSize.width / Double(width)
        var markers = DeskCameraMarkers()
        for marker in found.prefix(count) {
            guard markerIDs.contains(Int(marker.id)), marker.margin >= minimumMargin else { continue }
            let c = marker.corners
            markers.corners[Int(marker.id)] = [(c.0, c.1), (c.2, c.3), (c.4, c.5), (c.6, c.7)].map {
                CGPoint(x: $0.0 * scale, y: $0.1 * scale)
            }
        }
        return markers
    }
}
