//
//  DeskCameraPhotoRecord.swift
//  BetterCapture
//

import Foundation

/// Everything known about a photo of the mat. Saved as JSON, and meant to be understood without this app.
nonisolated struct DeskCameraPhotoRecord: Codable, Equatable, Sendable {

    enum Reference: String, Codable, Sendable {
        /// The mat's printed grid
        case grid
        /// Only the markers, since too much of the grid was covered
        case markers
    }

    struct Picture: Codable, Equatable, Sendable {
        let file: String
        let width: Int
        let height: Int
    }

    let id: String
    let takenAt: Date
    var about = """
        A photo of objects on a cutting mat, seen from above. All lengths are in millimetres. Mat positions \
        count from the corner of the mat's printed grid, x to the right and y down. For a photo pixel (x, y), \
        multiply photoToMat by (x, y, 1) and divide by the third number to get its mat position. In the flat \
        picture, the mat position is flatOrigin + pixel / flatPixelsPerMillimetre. Both are true at the mat's \
        surface only: the higher something is, the larger it looks.
        """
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
}
