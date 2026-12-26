//
//  DeskCameraTimingTests.swift
//  BetterCaptureTests
//

import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraTimingTests {

    // MARK: - Clock

    @Test func ignoresSlowFrames() throws {
        var clock = DeskCameraClock()
        #expect(clock.offset == nil)
        for frame in 0..<300 {
            let time = Double(frame) / 30
            let delay = frame.isMultiple(of: 7) ? 0.05 : 0.05 + Double(frame % 5) * 0.02
            clock.add(phoneTime: time, arrivalTime: 1000 + time + delay)
        }
        #expect(abs(try #require(clock.offset) - 1000.05) < 0.0001)
    }

    @Test func followsDriftingClocks() throws {
        var clock = DeskCameraClock()
        // The Mac's clock gains 100 microseconds every second, for ten minutes
        for frame in 0..<18_000 {
            let time = Double(frame) / 30
            clock.add(phoneTime: time, arrivalTime: 1000 + time * 1.0001)
        }
        #expect(abs(try #require(clock.offset) - 1000.06) < 0.003)
    }

    // MARK: - Audio

    private func timeline(writing frames: Int = 48_000) -> DeskCameraAudioTimeline {
        var timeline = DeskCameraAudioTimeline(sampleRate: 48_000)
        _ = timeline.place(frames: frames, at: 0)
        return timeline
    }

    @Test func startsExactlyOnTime() {
        var late = DeskCameraAudioTimeline(sampleRate: 48_000)
        #expect(late.place(frames: 512, at: 0.001) == .init(silence: 48))
        var early = DeskCameraAudioTimeline(sampleRate: 48_000)
        #expect(early.place(frames: 512, at: -0.001) == .init(skipped: 48))
        #expect(early.frameCount == 464)
    }

    @Test func leavesJitterAlone() {
        var timeline = timeline()
        #expect(timeline.place(frames: 512, at: 1.0015) == .init())
        #expect(timeline.frameCount == 48_512)
    }

    @Test func evensOutDriftOneFrameAtATime() {
        var behind = timeline()
        #expect(behind.place(frames: 512, at: 1.01) == .init(repeatsLast: true))
        #expect(behind.frameCount == 48_513)
        var ahead = timeline()
        #expect(ahead.place(frames: 512, at: 0.99) == .init(skipped: 1))
        #expect(ahead.frameCount == 48_511)
    }

    @Test func fillsMissingSoundWithSilence() {
        var timeline = timeline()
        #expect(timeline.place(frames: 512, at: 1.5) == .init(silence: 24_000))
        #expect(timeline.fill(upTo: 1) == 0)
        #expect(timeline.fill(upTo: 2) == 96_000 - 72_512)
        #expect(timeline.duration == 2)
    }

    @Test func dropsSoundThatIsAlreadyCovered() {
        var timeline = timeline()
        #expect(timeline.place(frames: 512, at: 0.5) == .init(skipped: 512))
        #expect(timeline.frameCount == 48_000)
    }

    @Test func staysInStepThroughTenMinutesOfDrift() {
        var timeline = DeskCameraAudioTimeline(sampleRate: 48_000)
        // This microphone runs 100 parts per million fast
        for buffer in 0..<56_250 {
            let time = Double(buffer * 512) / 48_000 / 1.0001
            _ = timeline.place(frames: 512, at: time)
        }
        #expect(abs(timeline.duration - 600 / 1.0001) < 0.01)
    }
}
