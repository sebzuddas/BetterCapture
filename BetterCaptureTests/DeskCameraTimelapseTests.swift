//
//  DeskCameraTimelapseTests.swift
//  BetterCaptureTests
//

import AVFoundation
import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraTimelapseTests {

    private func indexes(_ speed: DeskCameraTimelapseSpeed, keyFramesAt times: [Double]) -> [Int] {
        var timelapse = DeskCameraTimelapse(speed: speed)
        return times.compactMap { timelapse.index(ofKeyFrameAt: $0) }
    }

    @Test(arguments: [(DeskCameraTimelapseSpeed.x30, 601), (.x60, 301), (.x120, 151)])
    func keepsTheRightShareOfTenMinutes(speed: DeskCameraTimelapseSpeed, count: Int) {
        // The ultrawide camera's key frames come slightly early
        for spacing in [0.99883, 0.99997, 1, 1.0003] {
            let times = stride(from: 0, through: 600.1, by: spacing).map { $0 }
            let indexes = indexes(speed, keyFramesAt: times)
            #expect(abs(indexes.count - count) <= 1)
            #expect(indexes == Array(0..<indexes.count))
        }
    }

    @Test func extraKeyFramesDoNotSlowItDown() {
        #expect(indexes(.x30, keyFramesAt: [0, 0.3, 1, 1.2, 2, 3]) == [0, 1, 2, 3])
    }

    @Test func missingKeyFramesDoNotSpeedItUp() {
        #expect(indexes(.x30, keyFramesAt: [0, 1, 5, 6]) == [0, 1, 5, 6])
    }

    @Test func slowerSpeedsSkipKeyFrames() {
        #expect(indexes(.x60, keyFramesAt: [0, 1, 2, 3, 4]) == [0, 1, 2])
        #expect(indexes(.x120, keyFramesAt: (0...8).map(Double.init)) == [0, 1, 2])
    }

    @Test func writesKeyFramesAtThirtyPerSecond() async throws {
        let url = URL.temporaryDirectory.appending(path: "DeskCameraTimelapseTests-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }

        // 60 seconds at 5 fps, with a key frame every second
        let frames = try DeskCameraFrameFixtures.frames(count: 300, keyFrameInterval: 5, framesPerSecond: 5)
        let recorder = DeskCameraRecorder(url: url, quarterTurns: 0, recordsSound: true, timelapseSpeed: .x30)
        frames.forEach { recorder.append($0) }
        #expect(recorder.fileDuration == .seconds(2))
        #expect(await recorder.finish())

        let asset = AVURLAsset(url: url)
        #expect(abs(try await asset.load(.duration).seconds - 2) < 0.01)
        #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
    }

    @MainActor
    @Test func namesTimelapses() throws {
        let defaults = try #require(UserDefaults(suiteName: "DeskCameraTimelapseTests.\(UUID().uuidString)"))
        let settings = SettingsStore(defaults: defaults)
        #expect(settings.deskCameraTimelapseSpeed == .x30)
        settings.deskCameraMode = .timelapse
        let name = settings.generateDeskCameraOutputURL().lastPathComponent
        #expect(name.wholeMatch(of: /BetterCapture_Desk_Timelapse_\d{4}-\d\d-\d\d-\d\d\.\d\d\.\d\d\.mov/) != nil)
    }
}
