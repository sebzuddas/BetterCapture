//
//  DeskCameraAudioTrack.swift
//  BetterCapture
//

import AVFoundation

/// The microphone's sound in a desk recording, lined up with the picture
nonisolated struct DeskCameraAudioTrack {

    let input: AVAssetWriterInput
    private let format: CMAudioFormatDescription
    private let channelCount: Int
    private var timeline: DeskCameraAudioTimeline
    private var pending: [CMSampleBuffer] = []

    /// - Parameter sampleBuffer: Any of the microphone's buffers, which all share one format
    init?(matching sampleBuffer: CMSampleBuffer) {
        guard let source = sampleBuffer.formatDescription?.audioStreamBasicDescription,
              source.mSampleRate > 0, source.mChannelsPerFrame > 0 else { return nil }

        channelCount = Int(source.mChannelsPerFrame)
        timeline = DeskCameraAudioTimeline(sampleRate: source.mSampleRate)

        let bytesPerFrame = UInt32(channelCount * MemoryLayout<Float>.size)
        guard let format = try? CMAudioFormatDescription(audioStreamBasicDescription: AudioStreamBasicDescription(
            mSampleRate: source.mSampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: bytesPerFrame,
            mFramesPerPacket: 1,
            mBytesPerFrame: bytesPerFrame,
            mChannelsPerFrame: source.mChannelsPerFrame,
            mBitsPerChannel: 32,
            mReserved: 0
        )) else { return nil }
        self.format = format

        // The same as for screen recordings
        input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 256_000
        ])
        input.expectsMediaDataInRealTime = true
    }

    /// Adds sound that belongs at the given time, in seconds from the start of the movie
    mutating func append(_ sampleBuffer: CMSampleBuffer, at time: Double) throws {
        guard let channels = AudioSampleReader.channels(of: sampleBuffer),
              channels.count == channelCount, let frames = channels.first?.count,
              time + Double(frames) / timeline.sampleRate > 0 else { return }

        let start = timeline.frameCount
        let placement = timeline.place(frames: frames, at: time)

        var samples = [Float](repeating: 0, count: placement.silence * channelCount)
        samples.reserveCapacity(samples.count + (frames + 1) * channelCount)
        for frame in placement.skipped..<frames {
            for channel in channels { samples.append(channel[frame]) }
        }
        if placement.repeatsLast {
            samples.append(contentsOf: samples.suffix(channelCount))
        }
        try enqueue(samples, startingAt: start)
    }

    /// Fills up with silence when the microphone fell behind, since the writer would
    /// otherwise hold back the picture until sound arrives
    mutating func fill(upTo time: Double) throws {
        let start = timeline.frameCount
        let missing = timeline.fill(upTo: time)
        try enqueue([Float](repeating: 0, count: missing * channelCount), startingAt: start)
    }

    /// Hands waiting sound to the writer
    /// - Returns: Whether nothing is left waiting
    @discardableResult
    mutating func drain() -> Bool {
        while let next = pending.first, input.isReadyForMoreMediaData {
            guard input.append(next) else { return false }
            pending.removeFirst()
        }
        return pending.isEmpty
    }

    private mutating func enqueue(_ samples: [Float], startingAt frame: Int) throws {
        guard !samples.isEmpty else { return }
        let data = samples.withUnsafeBytes { Data($0) }
        pending.append(try CMSampleBuffer(
            dataBuffer: DeskCameraH264.blockBuffer(with: data),
            formatDescription: format,
            numSamples: samples.count / channelCount,
            presentationTimeStamp: CMTime(value: Int64(frame), timescale: CMTimeScale(timeline.sampleRate)),
            packetDescriptions: []
        ))
    }
}
