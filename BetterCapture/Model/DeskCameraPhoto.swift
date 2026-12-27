//
//  DeskCameraPhoto.swift
//  BetterCapture
//

import CoreGraphics
import simd

/// A picture of the mat that has been framed and measured, ready to be saved
nonisolated struct DeskCameraPhoto: Sendable {

    /// How far markers may be from where they belong, in millimetres
    private static let maximumMarkerError = 1.0

    let still: DeskCameraStill
    /// The part of the picture to save, in whole pixels and exactly 9:16
    let crop: CGRect
    let quarterTurns: Int
    /// From the whole picture's pixels to millimetres on the mat
    let pictureToMat: DeskCameraTransform
    let measuredWith: DeskCameraPhotoRecord.Reference
    let averageError: Double
    let markers: DeskCameraMarkers
    /// Where the markers turned out to be
    let layout: DeskCameraMatLayout

    /// The size of the saved photo, which is upright
    var size: CGSize {
        quarterTurns.isMultiple(of: 2) ? crop.size : CGSize(width: crop.height, height: crop.width)
    }

    /// From the whole picture's pixels to the saved photo's
    var pictureToPhoto: DeskCameraTransform {
        let frame = DeskCameraMatFrame(rect: crop)
        func place(_ x: Double, _ y: Double) -> SIMD3<Double> {
            let point = frame.position(of: CGPoint(x: x, y: y), quarterTurns: quarterTurns)
            return SIMD3(point.x * size.width, point.y * size.height, 1)
        }
        let origin = place(0, 0)
        return DeskCameraTransform(matrix: simd_double3x3(
            place(1, 0) - origin, place(0, 1) - origin, origin))
    }

    var photoToMat: DeskCameraTransform {
        pictureToPhoto.inverse.followed(by: pictureToMat)
    }

    /// Measures a picture against the mat's grid, or against its markers if too much of the grid is covered
    /// - Parameter frame: The part to save, in pixels of the whole picture
    @concurrent
    static func measured(
        _ still: DeskCameraStill, frame: CGRect, quarterTurns: Int, layout: DeskCameraMatLayout
    ) async throws(DeskCameraPhotoError) -> Self {
        let markers = DeskCameraMarkerFinder.markers(in: still.pixels)
        guard markers.corners.count >= 3 else { throw .tooFewMarkers }

        var layout = layout
        let result: (transform: DeskCameraTransform, error: Double)
        let reference: DeskCameraPhotoRecord.Reference
        if let grid = DeskCameraMatGrid.fit(still.luma, markers: markers, layout: layout) {
            (result, reference) = (grid, .grid)
            for (id, corners) in markers.corners {
                layout.corners[id] = corners.map(grid.transform.point)
            }
        } else {
            let pairs = markers.corners.flatMap { id, corners in zip(corners, layout.corners[id] ?? []) }
            guard let transform = DeskCameraTransform(from: pairs.map(\.0), to: pairs.map(\.1)) else {
                throw .tooFewMarkers
            }
            let errors = pairs.map { corner, known in
                let point = transform.point(at: corner)
                return hypot(point.x - known.x, point.y - known.y)
            }
            guard (errors.max() ?? 0) < maximumMarkerError else { throw .markersMoved }
            (result, reference) = ((transform, errors.reduce(0, +) / Double(errors.count)), .markers)
        }
        return Self(
            still: still, crop: crop(frame, quarterTurns: quarterTurns), quarterTurns: quarterTurns,
            pictureToMat: result.transform, measuredWith: reference, averageError: result.error,
            markers: markers, layout: layout)
    }

    /// The largest exact 9:16 part of the frame in whole pixels
    static func crop(_ frame: CGRect, quarterTurns: Int) -> CGRect {
        let isUpright = quarterTurns.isMultiple(of: 2)
        let unit = ((isUpright ? frame.width : frame.height) / 9 + 0.001).rounded(.down)
        let size = isUpright ? CGSize(width: 9 * unit, height: 16 * unit) : CGSize(width: 16 * unit, height: 9 * unit)
        return CGRect(
            origin: CGPoint(
                x: (frame.midX - size.width / 2).rounded(.down), y: (frame.midY - size.height / 2).rounded(.down)),
            size: size
        ).intersection(CGRect(origin: .zero, size: DeskCameraMarkers.pictureSize))
    }
}
