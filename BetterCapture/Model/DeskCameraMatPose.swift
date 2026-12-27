//
//  DeskCameraMatPose.swift
//  BetterCapture
//

import CoreGraphics

/// How the mat lies in the desk camera's picture.
///
/// This leaves out the camera's slight tilt, which is fine for framing but not for measuring.
nonisolated struct DeskCameraMatPose: Equatable, Sendable {

    /// The fewest markers that place the mat reliably
    static let minimumMarkerCount = 2
    /// How far markers may be from where they belong, on average. More means that something else was found
    private static let maximumError = 8.0

    /// Pixels per millimetre
    let scale: Double
    /// Clockwise, in radians
    let angle: Double
    /// Where the corner of the mat's grid is in the picture
    private let origin: CGPoint

    /// Finds the scale, angle and position that fit the markers best
    /// - Returns: `nil` if too few of them were found, or they don't fit the mat
    init?(markers: DeskCameraMarkers, layout: DeskCameraMatLayout) {
        let known = markers.corners.filter { layout.corners[$0.key]?.count == $0.value.count }
        guard known.count >= Self.minimumMarkerCount else { return nil }

        let pairs = known.flatMap { id, corners in zip(layout.corners[id] ?? [], corners) }
        let count = Double(pairs.count)
        let matCentre = CGPoint(x: pairs.map(\.0.x).reduce(0, +) / count, y: pairs.map(\.0.y).reduce(0, +) / count)
        let centre = CGPoint(x: pairs.map(\.1.x).reduce(0, +) / count, y: pairs.map(\.1.y).reduce(0, +) / count)

        var (along, across, spread) = (0.0, 0.0, 0.0)
        for (mat, picture) in pairs {
            let (mx, my) = (mat.x - matCentre.x, mat.y - matCentre.y)
            let (px, py) = (picture.x - centre.x, picture.y - centre.y)
            along += mx * px + my * py
            across += mx * py - my * px
            spread += mx * mx + my * my
        }
        scale = (along * along + across * across).squareRoot() / spread
        angle = atan2(across, along)
        origin = CGPoint(
            x: centre.x - scale * (cos(angle) * matCentre.x - sin(angle) * matCentre.y),
            y: centre.y - scale * (sin(angle) * matCentre.x + cos(angle) * matCentre.y)
        )
        guard scale > 0 else { return nil }

        let error = pairs.map { mat, picture in
            let expected = point(at: mat)
            return hypot(expected.x - picture.x, expected.y - picture.y) / scale
        }.reduce(0, +) / count
        guard error < Self.maximumError else { return nil }
    }

    /// The place in the picture of a point on the mat, given in millimetres
    func point(at mat: CGPoint) -> CGPoint {
        CGPoint(
            x: origin.x + scale * (cos(angle) * mat.x - sin(angle) * mat.y),
            y: origin.y + scale * (sin(angle) * mat.x + cos(angle) * mat.y)
        )
    }

    /// The mat's four corners in the picture
    func outline(of layout: DeskCameraMatLayout) -> [CGPoint] {
        let mat = layout.outline
        return [
            CGPoint(x: mat.minX, y: mat.minY), CGPoint(x: mat.maxX, y: mat.minY),
            CGPoint(x: mat.maxX, y: mat.maxY), CGPoint(x: mat.minX, y: mat.maxY)
        ].map(point)
    }
}
