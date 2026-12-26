//
//  DeskCameraLink.swift
//  BetterCapture
//

import Foundation

/// A connection to the phone that films the desk
nonisolated protocol DeskCameraLink: Sendable {

    /// Streams a camera until the task is cancelled or the connection fails.
    ///
    /// The phone's camera is free again once this returns.
    /// - Parameters:
    ///   - isZoomed: Whether the camera zooms in to 2x
    ///   - onFrame: Called for one frame at a time, away from the main actor
    func stream(
        _ lens: DeskCameraLens,
        isZoomed: Bool,
        onFrame: @escaping @Sendable (DeskCameraFrame) -> Void
    ) async throws
}
