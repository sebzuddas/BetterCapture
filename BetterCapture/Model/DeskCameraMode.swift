//
//  DeskCameraMode.swift
//  BetterCapture
//

import Foundation

/// What the desk camera records
nonisolated enum DeskCameraMode: String, CaseIterable, Sendable {
    case video
    case timelapse

    var label: String {
        switch self {
        case .video: "Video"
        case .timelapse: "Timelapse"
        }
    }
}
