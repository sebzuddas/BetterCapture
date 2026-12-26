//
//  DeskCameraZoomArea.swift
//  BetterCapture
//

import CoreGraphics

/// The part of the desk camera's picture that 2x zoom shows
nonisolated struct DeskCameraZoomArea: Equatable, Sendable {

    /// From 0 at the picture's left edge to 1 at its right edge
    var x = 0.5
    /// From 0 at the picture's top edge to 1 at its bottom edge
    var y = 0.5

    /// The area after dragging the picture like a map, stopping at the picture's edges
    /// - Parameters:
    ///   - drag: The dragged distance, as a share of the view's size
    ///   - quarterTurns: How far the view turns the picture clockwise
    func dragged(by drag: CGSize, quarterTurns: Int) -> Self {
        // The area can move by exactly its own size, so a share of the view is the same share of that
        let onPicture = drag.turnedClockwise(quarterTurns: 4 - quarterTurns)
        return Self(
            x: min(max(x - onPicture.width, 0), 1),
            y: min(max(y - onPicture.height, 0), 1)
        )
    }

    /// How far the view has to shift this area's picture to show another area, as a share of its size
    func shift(to other: Self, quarterTurns: Int) -> CGSize {
        CGSize(width: x - other.x, height: y - other.y).turnedClockwise(quarterTurns: quarterTurns)
    }
}

private nonisolated extension CGSize {

    /// Turned in 90-degree steps, with the y-axis pointing down
    func turnedClockwise(quarterTurns: Int) -> CGSize {
        switch quarterTurns & 3 {
        case 1: CGSize(width: -height, height: width)
        case 2: CGSize(width: -width, height: -height)
        case 3: CGSize(width: height, height: -width)
        default: self
        }
    }
}
