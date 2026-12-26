//
//  DeskCameraRecorderTests.swift
//  BetterCaptureTests
//

import AVFoundation
import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraRecorderTests {

    private let url = URL.temporaryDirectory.appending(path: "DeskCameraRecorderTests-\(UUID().uuidString).mov")

    private func sampleTimes(of track: AVAssetTrack, in asset: AVAsset) throws -> [Double] {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        reader.startReading()

        var times: [Double] = []
        while let sample = output.copyNextSampleBuffer() {
            guard sample.numSamples > 0 else { continue }
            times.append(sample.presentationTimeStamp.seconds)
        }
        return times
    }

    @Test func startsAtFirstKeyFrameAndTimeZero() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let frames = try DeskCameraFrameFixtures.frames(count: 90)
        let recorder = DeskCameraRecorder(url: url, quarterTurns: 0)

        // Joining in the middle has to wait for the key frame at 30
        frames.dropFirst(10).forEach { recorder.append($0) }
        #expect(await recorder.finish())

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let times = try sampleTimes(of: track, in: asset)
        #expect(times.count == 60)
        #expect(times.first == 0)
        #expect(abs(try await asset.load(.duration).seconds - 2) < 0.01)
    }

    @Test func keepsThePhonesTimestamps() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        var frames = try DeskCameraFrameFixtures.frames(count: 30)
        // The phone dropped some frames
        frames.removeSubrange(10..<20)
        let recorder = DeskCameraRecorder(url: url, quarterTurns: 0)
        frames.forEach { recorder.append($0) }
        #expect(await recorder.finish())

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let times = try sampleTimes(of: track, in: asset)
        #expect(times.count == 20)
        #expect(abs(times[10] - times[9] - 11.0 / 30) < 0.002)
    }

    @Test func leavesNoFileWithoutKeyFrame() async throws {
        let frames = try DeskCameraFrameFixtures.frames(count: 10)
        let recorder = DeskCameraRecorder(url: url, quarterTurns: 0)
        frames.dropFirst().forEach { recorder.append($0) }
        #expect(await recorder.finish() == false)
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }

    @Test(arguments: [(0, 1920, 1080), (1, 1080, 1920), (2, 1920, 1080), (3, 1080, 1920)])
    func keepsTurnedPictureAtTheOrigin(quarterTurns: Int, width: Int, height: Int) {
        let transform = DeskCameraRecorder.transform(
            quarterTurns: quarterTurns, dimensions: CMVideoDimensions(width: 1920, height: 1080))
        let frame = CGRect(x: 0, y: 0, width: 1920, height: 1080).applying(transform)
        #expect(frame == CGRect(x: 0, y: 0, width: width, height: height))
    }

    @MainActor
    @Test func namesFilesAfterTheDesk() throws {
        let defaults = try #require(UserDefaults(suiteName: "DeskCameraRecorderTests.\(UUID().uuidString)"))
        let name = SettingsStore(defaults: defaults).generateDeskCameraOutputURL().lastPathComponent
        #expect(name.wholeMatch(of: /BetterCapture_Desk_\d{4}-\d\d-\d\d-\d\d\.\d\d\.\d\d\.mov/) != nil)
    }
}
