//
//  DeskCameraTimelapse.swift
//  BetterCapture
//

import Foundation

/// Picks the key frames that make up a timelapse
nonisolated struct DeskCameraTimelapse {

    /// The time between the phone's key frames, in seconds. They can come slightly early or late.
    private static let keyFrameInterval = 1.0

    let speed: DeskCameraTimelapseSpeed
    private var lastIndex = -1

    init(speed: DeskCameraTimelapseSpeed) {
        self.speed = speed
    }

    /// The position in the timelapse of a key frame, or `nil` to leave it out.
    ///
    /// It follows from the time alone, so a missing or extra key frame doesn't change the speed.
    /// - Parameter elapsed: The phone's time since the first key frame, in seconds
    mutating func index(ofKeyFrameAt elapsed: Double) -> Int? {
        let index = Int((elapsed + Self.keyFrameInterval / 2) / speed.interval)
        guard index > lastIndex else { return nil }
        lastIndex = index
        return index
    }
}
