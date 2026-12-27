//
//  DeskCameraOptions.swift
//  BetterCapture
//

/// How the phone should film. Changing any of these restarts its camera.
nonisolated struct DeskCameraOptions: Equatable, Sendable {
    var lens: DeskCameraLens
    /// The area to zoom in to at 2x, if any
    var zoomArea: DeskCameraZoomArea?
    /// Whether to send the whole 4K picture, for the Mac to cut out what it needs
    var isWholePicture = false
    var isTorchOn = false
    var encoding = DeskCameraEncoding()
}
