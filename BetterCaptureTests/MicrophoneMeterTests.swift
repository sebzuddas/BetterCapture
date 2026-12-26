//
//  MicrophoneMeterTests.swift
//  BetterCaptureTests
//

import Foundation
import Testing
@testable import BetterCapture

struct MicrophoneMeterTests {

    private let start = ContinuousClock.now

    private func level(_ peak: Float) -> MicrophoneLevel {
        MicrophoneLevel(peak: peak, bands: [peak])
    }

    /// Feeds a level every 50 ms and returns the meter afterwards
    private func meter(_ levels: [(peak: Float?, seconds: Double)]) -> MicrophoneMeter {
        var meter = MicrophoneMeter()
        var time = start
        for (peak, seconds) in levels {
            for _ in 0..<Int(seconds * 20) {
                time += .milliseconds(50)
                meter.update(with: peak.map(level), at: time, silenceThreshold: -70)
            }
        }
        return meter
    }

    // MARK: - Silence

    @Test func amplifierSwitchedOffIsSilentAfterTwoSeconds() {
        #expect(!meter([(-76, 1.9)]).isSilent)
        #expect(meter([(-76, 2.2)]).isSilent)
    }

    @Test func quietRoomIsNotSilent() {
        #expect(!meter([(-63, 5)]).isSilent)
    }

    @Test func soundEndsSilenceAtOnce() {
        #expect(!meter([(-76, 3), (-30, 0.05)]).isSilent)
    }

    @Test func missingAudioIsSilent() {
        #expect(meter([(-30, 1), (nil, 2.2)]).isSilent)
    }

    // MARK: - Peak

    @Test func holdsPeakThenLetsGo() {
        #expect(meter([(-10, 0.05), (-60, 1.4)]).heldPeak == -10)
        #expect(meter([(-10, 0.05), (-60, 1.7)]).heldPeak < -30)
    }

    @Test func levelRisesAtOnceAndFallsGradually() {
        #expect(meter([(-60, 1), (-10, 0.05)]).peak == -10)
        let falling = meter([(-10, 0.05), (-60, 0.5)]).peak
        #expect(falling < -10 && falling > -60)
    }

    @Test func clippingStaysUntilCleared() {
        var clipped = meter([(0, 0.05), (-40, 5)])
        #expect(clipped.isClipping)
        clipped.clearClipping()
        #expect(!clipped.isClipping)
        #expect(!meter([(-0.5, 1)]).isClipping)
    }

    // MARK: - Settings

    @MainActor
    @Test func remembersThresholdPerMicrophone() throws {
        let defaults = try #require(UserDefaults(suiteName: "MicrophoneMeterTests.\(UUID().uuidString)"))
        let settings = SettingsStore(defaults: defaults)
        #expect(settings.silenceThreshold(forMicrophone: "a") == -70)
        settings.microphoneSilenceThresholds["a"] = -60
        #expect(settings.silenceThreshold(forMicrophone: "a") == -60)
        #expect(settings.silenceThreshold(forMicrophone: "b") == -70)
    }
}
