//
//  DeskCameraPhotoRecord.swift
//  BetterCapture
//

import CoreGraphics
import Foundation
import simd

/// Everything known about a photo of the mat. Saved as JSON, and meant to be understood without this app.
nonisolated struct DeskCameraPhotoRecord: Codable, Equatable, Sendable {

    enum Reference: String, Codable, Sendable {
        /// The mat's printed grid
        case grid
        /// Only the markers, since too much of the grid was covered
        case markers
    }

    /// What a photo is for when training a model
    enum Split: String, Codable, CaseIterable, Sendable {
        case train
        case val
    }

    struct Picture: Codable, Equatable, Sendable {
        let file: String
        let width: Int
        let height: Int
    }

    let id: String
    let takenAt: Date
    static let explanation = """
        A photo of objects on a cutting mat, seen from above. All lengths are in millimetres. Mat positions \
        count from the corner of the mat's printed grid, x to the right and y down. For a photo pixel (x, y), \
        multiply photoToMat by (x, y, 1) and divide by the third number to get its mat position. In the flat \
        picture, the mat position is flatOrigin + pixel / flatPixelsPerMillimetre. Both are true at the mat's \
        surface only: the higher something is, the larger it looks. Each object's outline is where it appears at \
        the mat's surface, and photoOutline is the same in photo pixels. Its length and width are its real size \
        if isCorrectedForHeight is true, and otherwise slightly too large.
        """

    var about = explanation
    let lens: String
    let photo: Picture
    let flat: Picture
    let flatPixelsPerMillimetre: Double
    let flatOrigin: [Double]
    /// Rows of the 3 x 3 matrix
    let photoToMat: [[Double]]
    let measuredWith: Reference
    /// How far off the grid's crossings or the markers' corners were on average, in millimetres
    let averageError: Double
    /// Each visible marker's corners in photo pixels, by its number. May be outside the photo
    let markers: [String: [[Double]]]
    /// The largest first. `nil` until someone looked for them
    var objects: [DeskCameraObject]?
    /// Whether the user said that this photo shows the bare mat, which helps against false finds
    var isEmptyMat: Bool?
    /// Decided by the first YOLO export, and kept so that a model is never tested with what it learned from
    var split: Split?

    /// From photo pixels to millimetres on the mat
    var transform: DeskCameraTransform {
        DeskCameraTransform(matrix: simd_double3x3(rows: photoToMat.map { SIMD3($0[0], $0[1], $0[2]) }))
    }

    /// How far the camera was above the mat, in millimetres. The further away, the fewer pixels per millimetre:
    /// 4.5 from 650 mm with the phone's main camera.
    var cameraHeight: Double {
        let toPhoto = transform.inverse
        let grid = DeskCameraMatLayout.grid
        let (a, b) = (toPhoto.point(at: CGPoint(x: grid.midX - 50, y: grid.midY)),
                      toPhoto.point(at: CGPoint(x: grid.midX + 50, y: grid.midY)))
        return 650 * 4.5 / (hypot(b.x - a.x, b.y - a.y) / 100)
    }

    /// Works out an object's size and its place in the photo
    func measured(_ object: DeskCameraObject) -> DeskCameraObject {
        var object = object
        let box = object.corrected(cameraHeight: cameraHeight).box
        let toPhoto = transform.inverse
        func rounded(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (point.x * 100).rounded() / 100, y: (point.y * 100).rounded() / 100)
        }
        object.outline = object.outline.map(rounded)
        object.length = box.map { ($0.length * 10).rounded() / 10 }
        object.width = box.map { ($0.width * 10).rounded() / 10 }
        object.isCorrectedForHeight = object.height != nil
        object.photoOutline = object.outline.map { rounded(toPhoto.point(at: $0)) }
        return object
    }

    var markerCornersOnMat: [[CGPoint]] {
        markers.values.map { $0.map { transform.point(at: CGPoint(x: $0[0], y: $0[1])) } }
    }
}
