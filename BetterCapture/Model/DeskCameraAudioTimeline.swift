//
//  DeskCameraAudioTimeline.swift
//  BetterCapture
//

import Foundation

/// Decides where microphone samples go in a recording.
///
/// A movie's audio plays back to back at a fixed rate, while the microphone, the phone and the
/// Mac each keep slightly different time. Small differences are evened out one sample at a time,
/// which can't be heard. Larger ones mean that sound is missing or came too early.
nonisolated struct DeskCameraAudioTimeline {

    /// What to do with a buffer before appending it
    struct Placement: Equatable {
        /// Silent frames to put in front
        var silence = 0
        /// Frames to leave out at the start
        var skipped = 0
        /// Whether to play the last frame twice
        var repeatsLast = false
    }

    /// Differences up to this are ignored, in seconds
    private static let tolerance = 0.002
    /// Differences from here on are corrected at once
    private static let jump = 0.04

    let sampleRate: Double
    /// Frames written so far
    private(set) var frameCount = 0

    var duration: Double { Double(frameCount) / sampleRate }

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
    }

    /// Places a buffer and counts it as written
    /// - Parameter time: When the buffer's first frame belongs, in seconds from the start of the movie
    mutating func place(frames: Int, at time: Double) -> Placement {
        let difference = Int((time * sampleRate).rounded()) - frameCount
        var placement = Placement()

        // The first buffer has to start exactly right
        if frameCount == 0 || abs(difference) >= Int(Self.jump * sampleRate) {
            placement.silence = max(difference, 0)
            placement.skipped = min(max(-difference, 0), frames)
        } else if difference > Int(Self.tolerance * sampleRate) {
            placement.repeatsLast = true
        } else if difference < -Int(Self.tolerance * sampleRate) {
            placement.skipped = min(1, frames)
        }

        let written = frames - placement.skipped
        placement.repeatsLast = placement.repeatsLast && written > 0
        frameCount += placement.silence + written + (placement.repeatsLast ? 1 : 0)
        return placement
    }

    /// Counts silence as written, up to a time in the movie
    /// - Returns: How many silent frames are needed
    mutating func fill(upTo time: Double) -> Int {
        let missing = max(Int((time * sampleRate).rounded()) - frameCount, 0)
        frameCount += missing
        return missing
    }
}
