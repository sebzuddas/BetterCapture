//
//  DeskCameraRecorder.swift
//  BetterCapture
//

import AVFoundation
import OSLog
import Synchronization

/// Writes the phone's video to a movie file as it arrives, without encoding it again,
/// along with the microphone's sound. A timelapse keeps only some key frames, and no sound.
nonisolated final class DeskCameraRecorder: Sendable {

    enum Event {
        /// The first frame has been written
        case started(hasSound: Bool)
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

        var timelapse: DeskCameraTimelapse?
        var audioTrack: DeskCameraAudioTrack?
        /// Sound from just before the start, since it arrives sooner than the picture it belongs to
        var earlySound: [(sampleBuffer: CMSampleBuffer, hostTime: CMTime)] = []
        /// See ``DeskCameraClock/offset``
        var clockOffset = 0.0
        var firstArrivalTime: CMTime?
    }

    /// How often the file is brought up to date, which is all that a crash can lose
    private static let fragmentInterval = CMTime(value: 1, timescale: 1)
    /// Shorter for a timelapse, where a second of the file takes far longer to record
    private static let timelapseFragmentInterval = CMTime(value: 5, timescale: 30)
    /// How long the last picture stays up
    private static let frameDuration = CMTime(value: 1, timescale: 30)
    /// How long to wait for the microphone before recording without sound, in seconds
    private static let microphoneTimeout = 3.0
    /// How much sound from before the start is kept, in seconds
    private static let earlySoundDuration = 2.0
    /// How far the sound may fall behind the picture before silence takes its place, in seconds
    private static let maximumSoundDelay = 1.0

    let url: URL
    let events: AsyncStream<Event>
    let timelapseSpeed: DeskCameraTimelapseSpeed?

    private let quarterTurns: Int
    private let recordsSound: Bool
    /// How much longer the picture takes to arrive than the sound, in seconds
    private let videoDelay: Double
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let state = Mutex(State())

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BetterCapture",
        category: "DeskCameraRecorder"
    )

    init(url: URL, quarterTurns: Int, recordsSound: Bool = false, videoDelay: Double = 0,
         timelapseSpeed: DeskCameraTimelapseSpeed? = nil) {
        self.url = url
        self.quarterTurns = quarterTurns
        self.timelapseSpeed = timelapseSpeed
        self.recordsSound = recordsSound && timelapseSpeed == nil
        self.videoDelay = videoDelay
        (events, eventContinuation) = AsyncStream.makeStream()
        state.withLock { $0.timelapse = timelapseSpeed.map(DeskCameraTimelapse.init) }
    }

    /// How long the file is so far
    var fileDuration: Duration {
        state.withLock { state in
            state.startTime == nil ? .zero : .seconds((state.lastTime + Self.frameDuration).seconds)
        }
    }

    /// The host time at which the file begins, in seconds, or `nil` before the first frame
    var fileStartTime: Double? {
        state.withLock { state in
            state.startTime.map { $0.seconds + state.clockOffset - videoDelay }
        }
    }

    /// Adds a frame. The recording begins with the first key frame, once there is sound to go with it.
    /// - Parameter clockOffset: See ``DeskCameraClock/offset``
    func append(_ frame: DeskCameraFrame, clockOffset: Double = 0) {
        state.withLock { state in
            guard !state.isFinished else { return }

            do {
                state.clockOffset = clockOffset
                if state.startTime == nil {
                    let firstArrivalTime = state.firstArrivalTime ?? frame.arrivalTime
                    state.firstArrivalTime = firstArrivalTime
                    let isWaitingForSound = recordsSound && state.earlySound.isEmpty
                        && (frame.arrivalTime - firstArrivalTime).seconds < Self.microphoneTimeout
                    guard frame.isKeyFrame, !isWaitingForSound else { return }
                    try start(with: frame, state: &state)
                }
                guard let startTime = state.startTime else { return }

                var time = frame.phoneTime - startTime
                if state.timelapse != nil {
                    guard frame.isKeyFrame,
                          let index = state.timelapse?.index(ofKeyFrameAt: time.seconds) else { return }
                    time = CMTime(
                        value: Int64(index), timescale: CMTimeScale(DeskCameraTimelapseSpeed.framesPerSecond))
                }
                state.pending.append(try frame.sampleBuffer(at: time))
                state.lastTime = time
                try state.audioTrack?.fill(upTo: time.seconds - Self.maximumSoundDelay)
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

    /// Adds sound from the microphone
    /// - Parameter hostTime: When it was captured, on the Mac's host clock
    func append(_ sound: CMSampleBuffer, at hostTime: CMTime) {
        state.withLock { state in
            guard !state.isFinished, recordsSound else { return }

            guard state.startTime != nil else {
                state.earlySound.append((sound, hostTime))
                state.earlySound.removeAll { (hostTime - $0.hostTime).seconds > Self.earlySoundDuration }
                return
            }
            addSound(sound, at: hostTime, state: &state)
            drain(&state)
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
                return state.pending.isEmpty && state.audioTrack?.drain() ?? true
            }
            if isDrained { break }
            try? await Task.sleep(for: .milliseconds(10))
        }

        let writer: AVAssetWriter? = state.withLock { state in
            state.isFinished = true
            guard let writer = state.writer, writer.status == .writing else { return nil }
            state.input?.markAsFinished()
            state.audioTrack?.input.markAsFinished()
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
        let writer = try AVAssetWriter(outputURL: url, fileType: url.pathExtension == "mp4" ? .mp4 : .mov)
        writer.movieFragmentInterval = timelapseSpeed == nil ? Self.fragmentInterval : Self.timelapseFragmentInterval

        let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: frame.format)
        input.expectsMediaDataInRealTime = true
        input.transform = Self.transform(quarterTurns: quarterTurns, dimensions: frame.format.dimensions)
        writer.add(input)

        let audioTrack = state.earlySound.first.flatMap { DeskCameraAudioTrack(matching: $0.sampleBuffer) }
        if let audioTrack {
            writer.add(audioTrack.input)
        }

        guard writer.startWriting() else {
            throw writer.error ?? AssetWriterError.failedToStartWriting(nil)
        }
        writer.startSession(atSourceTime: .zero)

        state.writer = writer
        state.input = input
        state.startTime = frame.phoneTime
        state.audioTrack = audioTrack
        for (sound, hostTime) in state.earlySound {
            addSound(sound, at: hostTime, state: &state)
        }
        state.earlySound = []
        eventContinuation.yield(.started(hasSound: audioTrack != nil))
    }

    private func addSound(_ sound: CMSampleBuffer, at hostTime: CMTime, state: inout State) {
        guard let startTime = state.startTime else { return }
        // The offset takes the quickest frame's delay for a difference between the clocks
        let phoneTime = hostTime.seconds - state.clockOffset + videoDelay
        do {
            try state.audioTrack?.append(sound, at: phoneTime - startTime.seconds)
        } catch {
            logger.error("Failed to add sound: \(error.localizedDescription)")
        }
    }

    private func drain(_ state: inout State) {
        guard let writer = state.writer, let input = state.input else { return }

        while let next = state.pending.first, writer.status == .writing, input.isReadyForMoreMediaData {
            guard input.append(next) else { return }
            state.pending.removeFirst()
        }
        if writer.status == .writing {
            state.audioTrack?.drain()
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
