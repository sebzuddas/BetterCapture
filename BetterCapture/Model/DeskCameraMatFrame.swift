//
//  DeskCameraMatFrame.swift
//  BetterCapture
//

import CoreGraphics

/// The part of the desk camera's picture that Mat mode shows. Always exactly 9:16 on screen.
nonisolated struct DeskCameraMatFrame: Equatable, Sendable {

    /// Which way the mat has to move on screen to fit into the picture again
    enum Hint: String, Sendable {
        case left, right, up, down
    }

    /// In pixels of the whole picture
    var rect: CGRect
    var hint: Hint?

    /// The largest frame, in the middle of the picture. Used until the mat has been found.
    static func whole(quarterTurns: Int) -> Self {
        let picture = CGRect(origin: .zero, size: DeskCameraMarkers.pictureSize)
        let aspectRatio = aspectRatio(quarterTurns: quarterTurns)
        let width = min(picture.width, picture.height * aspectRatio)
        return Self(rect: CGRect(centre: picture.centre, width: width, height: width / aspectRatio))
    }

    /// The frame around the mat's corners. The smallest gap to the mat is the buffer, and the other
    /// sides get whatever 9:16 needs.
    /// - Parameter buffer: In pixels
    static func around(_ corners: [CGPoint], buffer: Double, quarterTurns: Int) -> Self {
        let picture = CGRect(origin: .zero, size: DeskCameraMarkers.pictureSize)
        let mat = CGRect(around: corners).insetBy(dx: -buffer, dy: -buffer)
        let aspectRatio = aspectRatio(quarterTurns: quarterTurns)
        let width = min(max(mat.width, mat.height * aspectRatio), whole(quarterTurns: quarterTurns).rect.width)
        let wanted = CGRect(centre: mat.centre, width: width, height: width / aspectRatio)

        let x = min(max(wanted.minX, 0), picture.width - wanted.width)
        let y = min(max(wanted.minY, 0), picture.height - wanted.height)
        // How far the mat should move in the picture. Less than a tenth of the frame isn't worth a message
        let missing = CGSize(width: x - wanted.minX, height: y - wanted.minY)
        return Self(
            rect: CGRect(origin: CGPoint(x: x, y: y), size: wanted.size),
            hint: max(abs(missing.width), abs(missing.height)) > min(width, wanted.height) / 10
                ? hint(for: missing.turnedClockwise(quarterTurns: quarterTurns)) : nil
        )
    }

    /// The smallest gap between the mat and the frame's edges, in pixels. Negative if the mat is cut off.
    func buffer(around corners: [CGPoint]) -> Double {
        let mat = CGRect(around: corners)
        return min(mat.minX - rect.minX, rect.maxX - mat.maxX, mat.minY - rect.minY, rect.maxY - mat.maxY)
    }

    /// Where a point of the picture is on screen, from 0 to 1 across the frame
    func position(of point: CGPoint, quarterTurns: Int) -> CGPoint {
        let fromCentre = CGSize(
            width: (point.x - rect.midX) / rect.width, height: (point.y - rect.midY) / rect.height
        ).turnedClockwise(quarterTurns: quarterTurns)
        return CGPoint(x: fromCentre.width + 0.5, y: fromCentre.height + 0.5)
    }

    /// The frame's shape in the picture, which may lie on its side there
    private static func aspectRatio(quarterTurns: Int) -> Double {
        quarterTurns.isMultiple(of: 2) ? 9.0 / 16 : 16.0 / 9
    }

    private static func hint(for direction: CGSize) -> Hint {
        abs(direction.width) > abs(direction.height)
            ? (direction.width > 0 ? .right : .left)
            : (direction.height > 0 ? .down : .up)
    }
}

private nonisolated extension CGRect {

    var centre: CGPoint { CGPoint(x: midX, y: midY) }

    init(centre: CGPoint, width: Double, height: Double) {
        self.init(x: centre.x - width / 2, y: centre.y - height / 2, width: width, height: height)
    }
}

nonisolated extension CGRect {

    /// The smallest rectangle that holds all points
    init(around points: [CGPoint]) {
        let (x, y) = (points.map(\.x), points.map(\.y))
        let (minX, minY) = (x.min() ?? 0, y.min() ?? 0)
        self.init(x: minX, y: minY, width: (x.max() ?? 0) - minX, height: (y.max() ?? 0) - minY)
    }
}
