//
//  DeskCameraObject.swift
//  BetterCapture
//

import CoreGraphics
import Foundation

/// An object in a photo of the mat
nonisolated struct DeskCameraObject: Codable, Equatable, Identifiable, Sendable {

    /// Only for telling objects apart while the app runs
    var id = UUID()
    var name: String?
    var tags: [String] = []
    var notes = ""
    /// How far it reaches above the mat, in millimetres
    var height: Double?
    /// Round things such as pens are widest at half their height
    var isRound = false
    /// As it appears at the mat's surface, in millimetres
    var outline: DeskCameraOutline

    // Worked out from the above by ``DeskCameraPhotoRecord/measured(_:)``
    var length: Double?
    var width: Double?
    var isCorrectedForHeight = false
    var photoOutline: DeskCameraOutline?

    private enum CodingKeys: CodingKey {
        case name, tags, notes, height, isRound, outline, length, width, isCorrectedForHeight, photoOutline
    }

    init(outline: DeskCameraOutline) {
        self.outline = outline
    }

    /// The outline in the object's real size
    func corrected(cameraHeight: Double) -> DeskCameraOutline {
        guard let height else { return outline }
        let widest = isRound ? height / 2 : height
        return outline.scaled(by: (cameraHeight - widest) / cameraHeight)
    }
}
