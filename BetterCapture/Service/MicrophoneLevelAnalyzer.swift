//
//  MicrophoneLevelAnalyzer.swift
//  BetterCapture
//

import Accelerate
import CoreMedia

/// Measures a microphone's peak level and spectrum in dBFS.
///
/// The peak covers every sample since the last reading, so nothing loud is missed
/// however rarely the level is read.
nonisolated struct MicrophoneLevelAnalyzer {

    /// Long enough to tell apart frequencies at the low end of the spectrum
    static let fftSize = 2048

    private let transform = try? vDSP.DiscreteFourierTransform(
        count: fftSize, direction: .forward, transformType: .complexComplex, ofType: Float.self)
    private let window = vDSP.window(ofType: Float.self, usingSequence: .blackman, count: fftSize, isHalfWindow: false)

    private var peak: Float = 0
    /// The latest samples of all channels mixed together, at most ``fftSize``
    private var recent: [Float] = []
    private var sampleRate: Float = 0
    private var hasNewAudio = false

    mutating func ingest(_ sampleBuffer: CMSampleBuffer) {
        guard let channels = AudioSampleReader.channels(of: sampleBuffer), let first = channels.first, !first.isEmpty,
              let rate = sampleBuffer.formatDescription?.audioStreamBasicDescription?.mSampleRate else { return }

        if Float(rate) != sampleRate {
            sampleRate = Float(rate)
            recent = []
        }
        // Before mixing, since channels can cancel each other out
        peak = channels.reduce(peak) { max($0, vDSP.maximumMagnitude($1)) }

        let sum = channels.dropFirst().reduce(first) { vDSP.add($0, $1) }
        recent.append(contentsOf: vDSP.divide(sum, Float(channels.count)))
        recent.removeFirst(max(recent.count - Self.fftSize, 0))
        hasNewAudio = true
    }

    /// The level since the last call, or `nil` if no audio arrived
    mutating func read() -> MicrophoneLevel? {
        guard hasNewAudio else { return nil }
        defer {
            peak = 0
            hasNewAudio = false
        }
        return MicrophoneLevel(peak: MicrophoneLevel.decibels(peak), bands: bands())
    }

    private func bands() -> [Float] {
        guard let transform, recent.count == Self.fftSize else { return [] }

        let silence = [Float](repeating: 0, count: Self.fftSize)
        let (real, imaginary) = transform.transform(real: vDSP.multiply(recent, window), imaginary: silence)

        // A sine's energy is split between two mirrored bins and scaled by the window
        let scale = 2 / vDSP.sum(window)
        let magnitudes = vDSP.multiply(scale, vDSP.hypot(real[..<(Self.fftSize / 2)], imaginary[..<(Self.fftSize / 2)]))
        let binWidth = sampleRate / Float(Self.fftSize)

        return (0..<MicrophoneLevel.bandCount).compactMap { band in
            let lower = Int((MicrophoneLevel.lowerFrequency(ofBand: band) / binWidth).rounded())
            let upper = Int((MicrophoneLevel.lowerFrequency(ofBand: band + 1) / binWidth).rounded())
            guard lower < magnitudes.count else { return nil }
            // Low bands can be narrower than a bin
            let bins = lower..<min(max(upper, lower + 1), magnitudes.count)
            return MicrophoneLevel.decibels(vDSP.maximum(magnitudes[bins]))
        }
    }
}
