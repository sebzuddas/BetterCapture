//
//  DeskCameraRecorder.swift
//  BetterCapture
//

import AVFoundation
import OSLog
import Synchronization

/// Writes the phone's video to a movie file as it arrives, without encoding it again
nonisolated final class DeskCameraRecorder: Sendable {

    enum Event {
        /// The first frame has been written
        case started
        /// The file can't be written any more, for example because the disk is full
        case failed
    }

    /// The writer is only touched with the lock held
    private struct State: @unchecked Sendable {
        var writer: AVAssetWriter?
        var input: AVAssetWriterInput?
        /// The first frame's time on the phone's clock, which becomes time zero
        var startTime: CMTime?
        var lastTime = CMTime.zero
        /// Frames waiting for the writer. None may be dropped, since later ones build on them
        var pending: [CMSampleBuffer] = []
        var isFinished = false
    }

    /// How often the file is brought up to date, which is all that a crash can lose
    private static let fragmentInterval = CMTime(value: 1, timescale: 1)
    /// How long the last picture stays up
    private static let frameDuration = CMTime(value: 1, timescale: 30)

    let url: URL
    let events: AsyncStream<Event>

    private let quarterTurns: Int
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let state = Mutex(State())

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BetterCapture",
        category: "DeskCameraRecorder"
    )

    init(url: URL, quarterTurns: Int) {
        self.url = url
        self.quarterTurns = quarterTurns
        (events, eventContinuation) = AsyncStream.makeStream()
    }

    /// Adds a frame. The recording begins with the first key frame.
    func append(_ frame: DeskCameraFrame) {
        state.withLock { state in
            guard !state.isFinished else { return }

            do {
                if state.startTime == nil {
                    guard frame.isKeyFrame else { return }
                    try start(with: frame, state: &state)
                }
                guard let startTime = state.startTime else { return }

                let time = frame.phoneTime - startTime
                state.pending.append(try frame.sampleBuffer(at: time))
                state.lastTime = time
                drain(&state)
                if let writer = state.writer, writer.status == .failed {
                    throw writer.error ?? AssetWriterError.writingFailed(nil)
                }
            } catch {
                state.isFinished = true
                eventContinuation.yield(.failed)
                logger.error("Desk recording failed: \(error.localizedDescription)")
            }
        }
    }

    /// Completes the file.
    /// - Returns: Whether the file holds a complete recording
    func finish() async -> Bool {
        eventContinuation.finish()

        // Give the writer a moment to take what is still waiting
        for _ in 0..<100 {
            let isDrained = state.withLock { state in
                drain(&state)
                return state.pending.isEmpty
            }
            if isDrained { break }
            try? await Task.sleep(for: .milliseconds(10))
        }

        let writer: AVAssetWriter? = state.withLock { state in
            state.isFinished = true
            guard let writer = state.writer, writer.status == .writing else { return nil }
            state.input?.markAsFinished()
            writer.endSession(atSourceTime: state.lastTime + Self.frameDuration)
            return writer
        }
        guard let writer else { return false }

        await writer.finishWriting()
        if let error = writer.error {
            logger.error("Failed to finish desk recording: \(error.localizedDescription)")
        }
        return writer.status == .completed
    }

    // MARK: - Private

    private func start(with frame: DeskCameraFrame, state: inout State) throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.movieFragmentInterval = Self.fragmentInterval

        let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: frame.format)
        input.expectsMediaDataInRealTime = true
        input.transform = Self.transform(quarterTurns: quarterTurns, dimensions: frame.format.dimensions)
        writer.add(input)

        guard writer.startWriting() else {
            throw writer.error ?? AssetWriterError.failedToStartWriting(nil)
        }
        writer.startSession(atSourceTime: .zero)

        state.writer = writer
        state.input = input
        state.startTime = frame.phoneTime
        eventContinuation.yield(.started)
    }

    private func drain(_ state: inout State) {
        guard let writer = state.writer, let input = state.input else { return }

        while let next = state.pending.first, writer.status == .writing, input.isReadyForMoreMediaData {
            guard input.append(next) else { return }
            state.pending.removeFirst()
        }
    }

    /// Turns the picture clockwise and moves it back to the origin
    static func transform(quarterTurns: Int, dimensions: CMVideoDimensions) -> CGAffineTransform {
        let width = CGFloat(dimensions.width)
        let height = CGFloat(dimensions.height)

        return switch quarterTurns & 3 {
        case 1: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: height, ty: 0)
        case 2: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: width, ty: height)
        case 3: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: width)
        default: .identity
        }
    }
}
