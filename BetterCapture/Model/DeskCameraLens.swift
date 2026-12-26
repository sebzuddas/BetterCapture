//
//  DeskCameraLens.swift
//  BetterCapture
//

import Foundation

/// The phone cameras that can film the desk
nonisolated enum DeskCameraLens: String, CaseIterable, Sendable {
    case main
    case ultrawide

    var label: String {
        switch self {
        case .main: "Main"
        case .ultrawide: "Ultrawide"
        }
    }

    /// The camera's ID on the phone
    var cameraID: Int {
        switch self {
        case .main: 0
        case .ultrawide: 2
        }
    }

    /// The size of the picture that 2x zoom takes a quarter of. The ultrawide camera can't film in 4K.
    var zoomSourceSize: (width: Int, height: Int) {
        switch self {
        case .main: (3840, 2160)
        case .ultrawide: (2560, 1440)
        }
    }
}
