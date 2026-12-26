//
//  DeskCameraError.swift
//  BetterCapture
//

import Foundation

/// Why the desk camera can't be used right now
nonisolated enum DeskCameraError: LocalizedError, Equatable {
    case adbMissing
    case scrcpyMissing
    case phoneNotConnected
    case phoneNotAuthorised
    case cameraInUse
    case unexpectedData(scrcpyVersion: String)
    case streamEnded
    case writingFailed

    var errorDescription: String? {
        switch self {
        case .adbMissing:
            "adb is missing. Install it with: brew install android-platform-tools"
        case .scrcpyMissing:
            "scrcpy is missing. Install it with: brew install scrcpy"
        case .phoneNotConnected:
            "Phone not connected. Plug it in with a USB cable."
        case .phoneNotAuthorised:
            "Phone not authorised. Unlock it and allow USB debugging."
        case .cameraInUse:
            "The phone's camera is in use. Close other camera apps and scrcpy windows."
        case .unexpectedData(let version):
            "scrcpy \(version) sent data this app doesn't understand."
        case .streamEnded:
            "The phone stopped sending video."
        case .writingFailed:
            "The recording couldn't be written. Check that the disk isn't full."
        }
    }
}
