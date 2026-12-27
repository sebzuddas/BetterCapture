//
//  DeskCameraMarkers.swift
//  BetterCapture
//

import CoreGraphics

/// The mat's markers in one picture from the desk camera
nonisolated struct DeskCameraMarkers: Equatable, Sendable {

    /// The size of the picture that all positions refer to, in pixels
    static let pictureSize = CGSize(width: 3840, height: 2160)

    /// Each found marker's four corners in the picture, by its number
    var corners: [Int: [CGPoint]] = [:]
}
