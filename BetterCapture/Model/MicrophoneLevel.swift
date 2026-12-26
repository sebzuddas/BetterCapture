//
//  MicrophoneLevel.swift
//  BetterCapture
//

import Foundation

/// How loud the microphone was since the last reading, in dBFS
nonisolated struct MicrophoneLevel: Equatable {

    /// The quietest level the meter shows
    static let minimumDecibels: Float = -80
    /// The lowest and highest frequency of the spectrum, in Hz
    static let frequencyRange: ClosedRange<Float> = 80...16_000
    static let bandCount = 48

    /// The highest sample of any channel
    let peak: Float
    /// The loudest frequency within each band, evenly spaced on a logarithmic scale across
    /// ``frequencyRange``. Bands beyond what the sample rate allows are missing.
    let bands: [Float]

    static func decibels(_ amplitude: Float) -> Float {
        amplitude > 0 ? 20 * log10(amplitude) : -.infinity
    }

    /// Where a level lies between ``minimumDecibels`` and 0 dBFS, from 0 to 1
    static func position(of decibels: Float) -> Float {
        min(max(1 - decibels / minimumDecibels, 0), 1)
    }

    /// Where a frequency lies within ``frequencyRange``, from 0 to 1
    static func position(ofFrequency frequency: Float) -> Float {
        log(frequency / frequencyRange.lowerBound) / log(frequencyRange.upperBound / frequencyRange.lowerBound)
    }

    /// The frequency where a band begins, which is also where the one before it ends
    static func lowerFrequency(ofBand band: Int) -> Float {
        frequencyRange.lowerBound
            * pow(frequencyRange.upperBound / frequencyRange.lowerBound, Float(band) / Float(bandCount))
    }
}
