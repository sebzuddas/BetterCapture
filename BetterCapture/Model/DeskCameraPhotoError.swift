//
//  DeskCameraPhotoError.swift
//  BetterCapture
//

import Foundation

/// Why a photo of the mat couldn't be taken
nonisolated enum DeskCameraPhotoError: LocalizedError, Equatable {
    case notStill
    case tooFewMarkers
    case markersMoved
    case streamEnded
    case writingFailed

    var errorDescription: String? {
        switch self {
        case .notStill:
            "Something kept moving. Take your hands out of the picture and try again."
        case .tooFewMarkers:
            "At least three of the mat's markers have to be visible."
        case .markersMoved:
            "A marker has moved and the grid is too covered to measure with. Take one photo of the empty mat first."
        case .streamEnded:
            "The phone stopped sending video."
        case .writingFailed:
            "The photo couldn't be saved. Check the output folder and that the disk isn't full."
        }
    }
}
