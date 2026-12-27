//
//  DeskCameraMatTranscoderTests.swift
//  BetterCaptureTests
//

import AVFoundation
import Foundation
import Synchronization
import Testing
@testable import BetterCapture

struct DeskCameraMatTranscoderTests {

    private let frame = CGRect(x: 200, y: 100, width: 320, height: 180)

    /// The saved picture has to show what the live view does
    @Test(arguments: 0..<4)
    func cutsOutWhatTheLiveViewShows(quarterTurns: Int) {
        let frame = quarterTurns.isMultiple(of: 2) ? CGRect(x: 1300, y: 200, width: 900, height: 1600)
            : CGRect(x: 1000, y: 300, width: 1600, height: 900)
        let transform = DeskCameraMatTranscoder.transform(from: frame, height: 2160, quarterTurns: quarterTurns)
        for corner in [CGPoint(x: frame.minX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.midY)] {
            let shown = DeskCameraMatFrame(rect: frame).position(of: corner, quarterTurns: quarterTurns)
            let saved = CGPoint(x: corner.x, y: 2160 - corner.y).applying(transform)
            #expect(abs(saved.x - shown.x * 1080) < 0.001)
            #expect(abs(1920 - saved.y - shown.y * 1920) < 0.001)
        }
    }

    /// 20 minutes may never come near the 2 GB that they once took
    @MainActor
    @Test func staysSmall() throws {
        let settings = SettingsStore(defaults: try #require(UserDefaults(suiteName: "Transcoder.\(UUID().uuidString)")))
        for codec in VideoCodec.allCases {
            for quality in VideoQuality.allCases {
                (settings.videoCodec, settings.videoQuality) = (codec, quality)
                #expect(settings.deskCameraMatEncoding.bitRate * 20 * 60 / 8 <= 900_000_000)
            }
        }
    }

    @Test(arguments: [DeskCameraEncoding.Codec.h264, .hevc])
    func recordsUprightWithThePhonesTimes(codec: DeskCameraEncoding.Codec) async throws {
        let url = URL.temporaryDirectory.appending(path: "DeskCameraMatTranscoderTests-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let recorder = DeskCameraRecorder(url: url, quarterTurns: 0)
        let keyFrames = Mutex<[Double]>([])
        let transcoder = DeskCameraMatTranscoder(
            frame: frame, quarterTurns: 3, encoding: DeskCameraEncoding(codec: codec, bitRate: 4_000_000)
        ) { frame, clockOffset in
            if frame.isKeyFrame { keyFrames.withLock { $0.append(frame.phoneTime.seconds) } }
            recorder.append(frame, clockOffset: clockOffset)
        }

        // Joining in the middle has to wait for the key frame at 30, and the phone drops some
        var frames = try DeskCameraFrameFixtures.frames(count: 180)
        let start = frames[30].phoneTime.seconds
        frames.removeSubrange(175..<178)
        for (index, frame) in frames.dropFirst(10).enumerated() {
            if index == 60 { transcoder.follow(CGRect(x: 0, y: 0, width: 320, height: 180)) }
            transcoder.add(frame, clockOffset: 0)
        }
        await transcoder.finish()
        #expect(await recorder.finish())

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(try await track.load(.naturalSize) == CGSize(width: 1080, height: 1920))
        #expect(try await track.load(.preferredTransform) == .identity)
        #expect(try await track.load(.formatDescriptions).first?.mediaSubType == (codec == .h264 ? .h264 : .hevc))
        #expect(abs(try await asset.load(.duration).seconds - 5) < 0.01)
        // Every second one of the phone's, which come once a second
        #expect(keyFrames.withLock { $0.map { ($0 - start).rounded() } } == [0, 2, 4])

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        reader.startReading()
        var count = 0
        while let sample = output.copyNextSampleBuffer() { count += sample.numSamples }
        #expect(count == 147)
    }
}
