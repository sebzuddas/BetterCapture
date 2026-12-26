//
//  MicrophoneMeter.swift
//  BetterCapture
//

import Foundation

/// What the microphone meter shows, built up from one ``MicrophoneLevel`` after another
nonisolated struct MicrophoneMeter: Equatable {

    /// The level below which a microphone counts as silent.
    ///
    /// Measured on a Scarlett Solo with the microphone's amp: switched off it peaks at -76 dBFS,
    /// switched on in a quiet room it never drops below -63 dBFS.
    static let defaultSilenceThreshold: Float = -70

    private static let holdDuration = Duration.milliseconds(1500)
    private static let silenceDuration = Duration.seconds(2)
    /// How fast the level falls back, in dB per second
    private static let fallRate: Float = 40
    /// Just below 1, since the highest integer sample doesn't quite reach it
    private static let clippingLevel: Float = -0.01

    private(set) var peak = -Float.infinity
    private(set) var heldPeak = -Float.infinity
    private(set) var bands: [Float] = []
    /// Stays on until ``clearClipping()``
    private(set) var isClipping = false
    /// Whether the microphone has been silent for a while
    private(set) var isSilent = false

    private var heldSince: ContinuousClock.Instant?
    private var lastUpdate: ContinuousClock.Instant?
    private var lastSound: ContinuousClock.Instant?

    /// - Parameter level: `nil` when no audio arrived since the last update
    mutating func update(with level: MicrophoneLevel?, at time: ContinuousClock.Instant, silenceThreshold: Float) {
        let elapsed = lastUpdate.map { Float($0.duration(to: time) / .seconds(1)) } ?? 0
        let fall = Self.fallRate * elapsed
        lastUpdate = time

        let newPeak = level?.peak ?? -.infinity
        peak = max(newPeak, peak - fall)

        if newPeak >= heldPeak || heldSince.map({ $0.duration(to: time) > Self.holdDuration }) ?? true {
            heldPeak = peak
            heldSince = time
        }

        let newBands = level?.bands ?? []
        bands = (0..<max(bands.count, newBands.count)).map { index in
            max(
                index < newBands.count ? newBands[index] : -.infinity,
                index < bands.count ? bands[index] - fall : -.infinity
            )
        }

        if newPeak >= Self.clippingLevel {
            isClipping = true
        }

        if newPeak >= silenceThreshold || lastSound == nil {
            lastSound = time
        }
        isSilent = lastSound.map { $0.duration(to: time) >= Self.silenceDuration } ?? false
    }

    mutating func clearClipping() {
        isClipping = false
    }
}
