//
//  DeskCameraPairInfo.swift
//  BetterCapture
//

import Foundation

/// Tells an editor how to line up a screen recording and a desk recording made at the same time
nonisolated struct DeskCameraPairInfo: Codable, Equatable {
    let screenFile: String
    let deskFile: String
    /// Where the desk clip begins on the screen recording's timeline. Negative if it began first.
    let deskStartsAtSeconds: Double
    /// How much faster than real life the desk clip plays, if it is a timelapse
    let deskTimelapseSpeed: Int?

    /// - Parameters:
    ///   - screenStart: The Mac's host time at the start of the screen recording's file, in seconds
    ///   - deskStart: The same for the desk clip
    init(
        screenURL: URL, screenStart: Double, deskURL: URL, deskStart: Double,
        timelapseSpeed: DeskCameraTimelapseSpeed? = nil
    ) {
        screenFile = screenURL.lastPathComponent
        deskFile = deskURL.lastPathComponent
        deskStartsAtSeconds = ((deskStart - screenStart) * 1000).rounded() / 1000
        deskTimelapseSpeed = timelapseSpeed?.rawValue
    }

    /// Saves the info beside the desk clip, under the same name
    func write(besideDeskClip url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url.deletingPathExtension().appendingPathExtension("json"))
    }
}
