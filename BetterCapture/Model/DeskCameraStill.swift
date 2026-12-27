//
//  DeskCameraStill.swift
//  BetterCapture
//

import CoreVideo

/// A sharp 4K picture from the desk camera. Its pixels never change, which makes it `Sendable`.
nonisolated struct DeskCameraStill: @unchecked Sendable {
    let pixels: CVPixelBuffer
    let luma: DeskCameraLuma
}
