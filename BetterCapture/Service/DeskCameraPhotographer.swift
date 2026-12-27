//
//  DeskCameraPhotographer.swift
//  BetterCapture
//

import CoreMedia
import CoreVideo
import Synchronization
import VideoToolbox

/// Takes 4K pictures out of the phone's stream.
///
/// It only decodes key frames, which the phone sends once a second and which need no others,
/// and only while a picture is being taken. The decoder is only touched with the lock held.
nonisolated final class DeskCameraPhotographer: Sendable {

    private struct Picture: @unchecked Sendable {
        let pixels: CVPixelBuffer
    }

    private struct State: @unchecked Sendable {
        var pictures: AsyncStream<Picture>.Continuation?
        var session: VTDecompressionSession?
        /// Still encoded, so that keeping it costs nothing
        var lastKeyFrame: DeskCameraFrame?
        var isFinished = false
    }

    /// About five seconds
    private static let maximumPictureCount = 6

    private let state = Mutex(State())

    /// Waits until two pictures in a row look the same, so that nothing is blurred and no hand is in the way
    /// - Parameter area: Where to look for movement, in pixels
    @concurrent
    func takeStill(watching area: CGRect) async throws(DeskCameraPhotoError) -> DeskCameraStill {
        let (pictures, continuation) = AsyncStream.makeStream(of: Picture.self, bufferingPolicy: .bufferingNewest(2))
        let isFinished = state.withLock { state in
            state.pictures = continuation
            // Saves waiting a second for the first picture
            if let frame = state.lastKeyFrame { Self.decode(frame, with: &state) }
            return state.isFinished
        }
        guard !isFinished else { throw .streamEnded }
        defer { state.withLock { Self.stop(&$0) } }

        var previous: DeskCameraLuma?
        var count = 0
        for await picture in pictures {
            guard let luma = DeskCameraLuma(picture.pixels) else { continue }
            if let previous, luma.isStill(comparedTo: previous, in: area) {
                return DeskCameraStill(pixels: picture.pixels, luma: luma)
            }
            previous = luma
            count += 1
            guard count < Self.maximumPictureCount else { throw .notStill }
        }
        throw .streamEnded
    }

    func add(_ frame: DeskCameraFrame) {
        guard frame.isKeyFrame else { return }
        state.withLock { state in
            state.lastKeyFrame = frame
            Self.decode(frame, with: &state)
        }
    }

    private static func decode(_ frame: DeskCameraFrame, with state: inout State) {
        guard let pictures = state.pictures else { return }
        if state.session.map({ !VTDecompressionSessionCanAcceptFormatDescription($0, formatDescription: frame.format) }) ?? true {
            state.session.map(VTDecompressionSessionInvalidate)
            state.session = nil
            VTDecompressionSessionCreate(
                allocator: nil, formatDescription: frame.format, decoderSpecification: nil,
                imageBufferAttributes: [
                    kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                ] as CFDictionary,
                outputCallback: nil, decompressionSessionOut: &state.session)
        }
        guard let session = state.session,
              let sampleBuffer = try? frame.sampleBuffer(at: frame.phoneTime) else { return }
        VTDecompressionSessionDecodeFrame(
            session, sampleBuffer: sampleBuffer, flags: [], infoFlagsOut: nil
        ) { _, _, pixels, _, _ in
            if let pixels { pictures.yield(Picture(pixels: pixels)) }
        }
    }

    /// Call when no more frames will come
    func finish() {
        state.withLock { state in
            state.isFinished = true
            Self.stop(&state)
        }
    }

    private static func stop(_ state: inout State) {
        state.pictures?.finish()
        state.pictures = nil
        state.session.map(VTDecompressionSessionInvalidate)
        state.session = nil
    }
}
