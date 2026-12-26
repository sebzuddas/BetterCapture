//
//  MicrophoneLevelAnalyzerTests.swift
//  BetterCaptureTests
//

import CoreMedia
import Foundation
import Testing
@testable import BetterCapture

struct MicrophoneLevelAnalyzerTests {

    private enum SampleFormat: CaseIterable {
        case int16, int24, int32, float32

        var bytes: UInt32 {
            switch self {
            case .int16: 2
            case .int24: 3
            case .int32, .float32: 4
            }
        }

        func encode(_ value: Float) -> [UInt8] {
            let scaled = Double(value)
            switch self {
            case .int16: return withUnsafeBytes(of: Int16(scaled * 0x7FFF)) { Array($0) }
            case .int24: return withUnsafeBytes(of: Int32(scaled * 0x7F_FFFF)) { Array($0.prefix(3)) }
            case .int32: return withUnsafeBytes(of: Int32(scaled * 0x7FFF_FFFF)) { Array($0) }
            case .float32: return withUnsafeBytes(of: value) { Array($0) }
            }
        }
    }

    /// Interleaved audio, with one closure per channel turning a frame's index into its sample
    private func buffer(
        _ format: SampleFormat = .float32,
        rate: Double = 48_000,
        frames: Int = 2048,
        channels: [(Int) -> Float]
    ) throws -> CMSampleBuffer {
        let bytesPerFrame = format.bytes * UInt32(channels.count)
        let description = try CMAudioFormatDescription(audioStreamBasicDescription: AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: (format == .float32 ? kAudioFormatFlagIsFloat : kAudioFormatFlagIsSignedInteger)
                | kAudioFormatFlagIsPacked,
            mBytesPerPacket: bytesPerFrame, mFramesPerPacket: 1, mBytesPerFrame: bytesPerFrame,
            mChannelsPerFrame: UInt32(channels.count), mBitsPerChannel: format.bytes * 8, mReserved: 0
        ))
        let data = Data((0..<frames).flatMap { frame in channels.flatMap { format.encode($0(frame)) } })
        return try CMSampleBuffer(
            dataBuffer: DeskCameraH264.blockBuffer(with: data), formatDescription: description, numSamples: frames,
            presentationTimeStamp: .zero, packetDescriptions: []
        )
    }

    private func sine(bin: Int, amplitude: Float = 1) -> (Int) -> Float {
        { amplitude * sin(2 * .pi * Float(bin * $0 % 2048) / 2048) }
    }

    @Test(arguments: SampleFormat.allCases)
    private func readsLevelOfEveryFormat(format: SampleFormat) throws {
        var analyzer = MicrophoneLevelAnalyzer()
        analyzer.ingest(try buffer(format, channels: [sine(bin: 64, amplitude: 0.5)]))
        let level = analyzer.read()
        #expect(abs(try #require(level).peak + 6.02) < 0.05)
    }

    @Test func fullScaleSineReadsZeroDecibels() throws {
        var analyzer = MicrophoneLevelAnalyzer()
        analyzer.ingest(try buffer(channels: [sine(bin: 64)]))
        let reading = analyzer.read()
        let level = try #require(reading)
        #expect(abs(level.peak) < 0.01)
        #expect(abs(try #require(level.bands.max())) < 1)

        // 1500 Hz has to show up in the band that covers it
        let loudest = try #require(level.bands.indices.max { level.bands[$0] < level.bands[$1] })
        #expect(MicrophoneLevel.lowerFrequency(ofBand: loudest) < 1520)
        #expect(MicrophoneLevel.lowerFrequency(ofBand: loudest + 1) > 1480)
    }

    @Test func findsPeakAnywhereInTheBuffer() throws {
        var analyzer = MicrophoneLevelAnalyzer()
        analyzer.ingest(try buffer(frames: 4096, channels: [{ $0 == 3 ? 1 : 0 }]))
        analyzer.ingest(try buffer(frames: 512, channels: [{ _ in 0 }]))
        #expect(analyzer.read()?.peak == 0)
    }

    @Test func opposedChannelsDoNotCancelThePeak() throws {
        var analyzer = MicrophoneLevelAnalyzer()
        analyzer.ingest(try buffer(channels: [{ _ in 0.5 }, { _ in -0.5 }]))
        let level = analyzer.read()
        #expect(abs(try #require(level).peak + 6.02) < 0.05)
    }

    @Test func limitsSpectrumToTheSampleRate() throws {
        var analyzer = MicrophoneLevelAnalyzer()
        analyzer.ingest(try buffer(rate: 16_000, channels: [sine(bin: 64)]))
        let level = analyzer.read()
        let bandCount = try #require(level).bands.count
        #expect(bandCount < MicrophoneLevel.bandCount)
        #expect(MicrophoneLevel.lowerFrequency(ofBand: bandCount - 1) < 8000)
    }

    @Test func readsNothingWithoutNewAudio() throws {
        var analyzer = MicrophoneLevelAnalyzer()
        #expect(analyzer.read() == nil)
        analyzer.ingest(try buffer(channels: [sine(bin: 64)]))
        #expect(analyzer.read() != nil)
        #expect(analyzer.read() == nil)
    }
}
