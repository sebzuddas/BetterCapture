//
//  AssetWriterStillScreenTests.swift
//  BetterCaptureTests
//

import AVFoundation
import Testing
@testable import BetterCapture

/// Tests for recordings of a screen that doesn't change, which delivers hardly any frames.
extension AssetWriterTests {

    /// The second duration is longer than the writer fills with repeated frames
    @Test(arguments: [7, 40])
    func stillScreenIsRecordedUntilTheStop(seconds: Int) async throws {
        let settings = makeStore()
        settings.captureMicrophone = true
        settings.frameRate = .fps30

        let assetWriter = AssetWriter()
        try assetWriter.setup(url: makeOutputURL(), settings: settings, videoSize: videoSize)
        try assetWriter.startWriting()
        assetWriter.appendVideoSample(try makeVideoSampleBuffer(at: .zero))
        assetWriter.appendMicrophoneSample(try makeSilentAudioSampleBuffer(at: .zero))

        let end = CMTime(value: CMTimeValue(seconds), timescale: 1)
        let result = try await assetWriter.finishWriting(at: end)
        defer { try? FileManager.default.removeItem(at: result.url) }

        let asset = AVURLAsset(url: result.url)
        for mediaType in [AVMediaType.video, .audio] {
            let track = try #require(await asset.loadTracks(withMediaType: mediaType).first)
            #expect(try await track.load(.timeRange).end == end)
        }
    }

    @Test func stoppingWhilePausedEndsAtThePause() async throws {
        let settings = makeStore()
        settings.frameRate = .fps30

        let assetWriter = AssetWriter()
        try assetWriter.setup(url: makeOutputURL(), settings: settings, videoSize: videoSize)
        try assetWriter.startWriting()
        assetWriter.appendVideoSample(try makeVideoSampleBuffer(at: .zero))

        // Four seconds are recorded: one before the first pause, and three between the two
        assetWriter.pause(at: CMTime(value: 1, timescale: 1))
        assetWriter.resume(at: CMTime(value: 3, timescale: 1))
        assetWriter.pause(at: CMTime(value: 6, timescale: 1))

        let result = try await assetWriter.finishWriting(at: CMTime(value: 20, timescale: 1))
        defer { try? FileManager.default.removeItem(at: result.url) }

        let duration = try await AVURLAsset(url: result.url).load(.duration)
        #expect(duration == CMTime(value: 4, timescale: 1))
    }
}
