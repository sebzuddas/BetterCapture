//
//  MonoMicrophoneTests.swift
//  BetterCaptureTests
//

import AVFoundation
import Testing
@testable import BetterCapture

/// Tests for a microphone that only arrives on the left, as from an audio interface
extension AssetWriterTests {

    @Test func mixingKeepsTheVolumeAndTheTime() throws {
        let time = CMTime(value: 4800, timescale: 48000)
        let mono = try leftOnlySampleBuffer(at: time).mixedToMono()

        let channels = try #require(AudioSampleReader.channels(of: mono))
        #expect(channels.count == 2)
        #expect(channels[0] == channels[1])
        #expect(channels[0].count == 1024)
        #expect(abs((channels[0].max() ?? 0) - 0.5) < 0.01)
        #expect(mono.presentationTimeStamp == time)
    }

    @Test func mixingDoesNotGoOverTheMaximum() throws {
        let mono = try leftOnlySampleBuffer(at: .zero, left: 0.8, right: 0.8).mixedToMono()
        #expect(AudioSampleReader.channels(of: mono)?[0].max() == 1)
    }

    @Test(arguments: [true, false])
    func monoMicrophoneIsRecordedOnBothSides(isMono: Bool) async throws {
        let settings = makeStore()
        settings.captureMicrophone = true
        settings.isMicrophoneMono = isMono

        let assetWriter = AssetWriter()
        try assetWriter.setup(url: makeOutputURL(), settings: settings, videoSize: videoSize)
        try assetWriter.startWriting()
        for index in 0..<40 {
            assetWriter.appendMicrophoneSample(
                try leftOnlySampleBuffer(at: CMTime(value: CMTimeValue(index * 1024), timescale: 48000)))
        }
        let result = try await assetWriter.finishWriting()
        defer { try? FileManager.default.removeItem(at: result.url) }

        let peaks = try await peaks(of: result.url)
        #expect(peaks.count == 2)
        #expect(abs(peaks[0] - 0.5) < 0.05)
        #expect(abs(peaks[1] - (isMono ? 0.5 : 0)) < 0.05)
    }

    @Test func phoneRecordingHasMonoSoundOnBothSides() async throws {
        let sound = try leftOnlySampleBuffer(at: .zero).mixedToMono()
        var track = try #require(DeskCameraAudioTrack(matching: sound))
        let url = makeOutputURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.add(track.input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for index in 0..<40 {
            try track.append(leftOnlySampleBuffer(at: .zero).mixedToMono(), at: Double(index * 1024) / 48000)
        }
        let isDrained = track.drain()
        #expect(isDrained)
        track.input.markAsFinished()
        await writer.finishWriting()

        let peaks = try await peaks(of: url)
        #expect(peaks.count == 2)
        #expect(peaks.allSatisfy { abs($0 - 0.5) < 0.05 })
    }

    // MARK: - Helpers

    /// 1024 frames of a 440 Hz tone at 48 kHz
    private func leftOnlySampleBuffer(at time: CMTime, left: Float = 0.5, right: Float = 0) throws -> CMSampleBuffer {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024))
        let channels = try #require(buffer.floatChannelData)
        buffer.frameLength = 1024
        let start = Int(time.seconds * 48000)
        for frame in 0..<1024 {
            let phase: Float = 2 * .pi * 440 * Float(start + frame) / 48000
            channels[0][frame] = left * sin(phase)
            channels[1][frame] = right * sin(phase)
        }
        return try #require(buffer.makeSampleBuffer(at: time, formatDescription: format.formatDescription))
    }

    /// The loudest sample of each side of the file's sound, away from its ends
    private func peaks(of url: URL) async throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(
            pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let channels = try #require(buffer.floatChannelData)
        let frames = Int(buffer.frameLength)
        return (0..<Int(file.processingFormat.channelCount)).map { channel in
            (frames / 4..<frames * 3 / 4).map { abs(channels[channel][$0]) }.max() ?? 0
        }
    }
}
