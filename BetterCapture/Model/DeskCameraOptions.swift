//
//  DeskCameraOptions.swift
//  BetterCapture
//

/// How the phone should film. Changing any of these restarts its camera.
nonisolated struct DeskCameraOptions: Equatable, Sendable {
    var lens: DeskCameraLens
    /// Whether the camera zooms in to 2x
    var isZoomed = false
    var isTorchOn = false
}
