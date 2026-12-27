//
//  DeskCameraMatLayout.swift
//  BetterCapture
//

import CoreGraphics

/// Where things are on the cutting mat, in millimetres from the corner of its printed grid
nonisolated struct DeskCameraMatLayout: Codable, Equatable, Sendable {

    /// Each marker's four corners, by its number, in the order in which AprilTag reports them
    var corners: [Int: [CGPoint]]
    /// The whole mat
    let outline: CGRect

    /// The printed grid, which is where objects belong
    static let grid = CGRect(x: 0, y: 0, width: 280, height: 190)

    /// The user's own mat, whose markers were cut out and stuck on by hand.
    /// Measured against its printed grid on 2026-12-27. Photos keep it up to date.
    static let standard = Self(
        corners: [
            0: [CGPoint(x: 245.8, y: 5.2), CGPoint(x: 245.5, y: 35.2), CGPoint(x: 275.6, y: 35), CGPoint(x: 275.9, y: 5.1)],
            1: [CGPoint(x: 245.6, y: 155.6), CGPoint(x: 245.7, y: 185.5), CGPoint(x: 275.8, y: 185.7), CGPoint(x: 275.6, y: 155.8)],
            2: [CGPoint(x: 4.9, y: 155.9), CGPoint(x: 5, y: 186), CGPoint(x: 34.9, y: 185.5), CGPoint(x: 34.8, y: 155.5)],
            3: [CGPoint(x: 4.9, y: 4.7), CGPoint(x: 4.9, y: 34.7), CGPoint(x: 34.9, y: 34.9), CGPoint(x: 34.8, y: 5)]
        ],
        outline: CGRect(x: -12.5, y: -15, width: 302, height: 220.5)
    )
}
