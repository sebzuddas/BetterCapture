//
//  DeskCameraOptions.swift
//  BetterCapture
//

/// How the phone should film. Changing any of these restarts its camera.
nonisolated struct DeskCameraOptions: Equatable, Sendable {
    var lens: DeskCameraLens
    /// The area to zoom in to at 2x, if any
    var zoomArea: DeskCameraZoomArea?
    var isTorchOn = false
    var encoding = DeskCameraEncoding()
}
