//
//  DeskCameraTimelapseSpeed.swift
//  BetterCapture
//

import Foundation

/// How much faster than real life a timelapse plays
nonisolated enum DeskCameraTimelapseSpeed: Int, CaseIterable, Sendable {
    case x30 = 30
    case x60 = 60
    case x120 = 120

    static let framesPerSecond = 30

    /// The time between two pictures, in seconds
    var interval: Double {
        Double(rawValue) / Double(Self.framesPerSecond)
    }

    var label: String {
        switch self {
        case .x30: "30x (1 hour becomes 2 minutes)"
        case .x60: "60x (1 hour becomes 1 minute)"
        case .x120: "120x (1 hour becomes 30 seconds)"
        }
    }
}
