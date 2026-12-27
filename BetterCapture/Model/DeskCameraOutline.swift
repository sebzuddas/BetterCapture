//
//  DeskCameraOutline.swift
//  BetterCapture
//

import CoreGraphics

/// The shape of an object, in millimetres on the mat
nonisolated struct DeskCameraOutline: Codable, Equatable, Sendable {

    /// The smallest rectangle around a shape
    struct Box: Equatable, Sendable {
        let length: Double
        let width: Double
        /// The direction of the longer side, in radians
        let angle: Double
        /// The corner from which the length and the width go in positive directions
        let corner: CGPoint
    }

    var outer: [CGPoint]
    var holes: [[CGPoint]] = []

    var loops: [[CGPoint]] { [outer] + holes }

    /// In square millimetres, without the holes
    var area: Double {
        Self.area(of: outer) - holes.map(Self.area).reduce(0, +)
    }

    var centre: CGPoint {
        let count = Double(max(outer.count, 1))
        return CGPoint(x: outer.map(\.x).reduce(0, +) / count, y: outer.map(\.y).reduce(0, +) / count)
    }

    func contains(_ point: CGPoint) -> Bool {
        let path = CGMutablePath()
        path.addLines(between: outer)
        path.closeSubpath()
        return path.contains(point)
    }

    /// Changes the size, which leaves the shape's centre where it is
    func scaled(by factor: Double) -> Self {
        let centre = centre
        return map { CGPoint(x: centre.x + ($0.x - centre.x) * factor, y: centre.y + ($0.y - centre.y) * factor) }
    }

    func map(_ transform: (CGPoint) -> CGPoint) -> Self {
        Self(outer: outer.map(transform), holes: holes.map { $0.map(transform) })
    }

    /// One side of the smallest rectangle always lies along a side of the convex hull
    var box: Box? {
        let hull = Self.hull(of: outer)
        guard hull.count >= 3 else { return nil }
        let boxes = hull.indices.map { index -> Box in
            let (a, b) = (hull[index], hull[(index + 1) % hull.count])
            let angle = atan2(b.y - a.y, b.x - a.x)
            let first = Self.box(around: hull, angle: angle)
            return first.length >= first.width ? first : Self.box(around: hull, angle: angle + Double.pi / 2)
        }
        return boxes.min { $0.length * $0.width < $1.length * $1.width }
    }

    /// The shape lying straight, with its length along x, beginning at zero, and y pointing up as in CAD
    var straightened: Self {
        guard let box else { return self }
        let (cosine, sine) = (cos(box.angle), sin(box.angle))
        return map { point in
            let (x, y) = (point.x - box.corner.x, point.y - box.corner.y)
            return CGPoint(x: x * cosine + y * sine, y: box.width - (y * cosine - x * sine))
        }
    }

    private static func box(around points: [CGPoint], angle: Double) -> Box {
        let (cosine, sine) = (cos(angle), sin(angle))
        let along = points.map { $0.x * cosine + $0.y * sine }
        let across = points.map { $0.y * cosine - $0.x * sine }
        let (left, top) = (along.min() ?? 0, across.min() ?? 0)
        return Box(
            length: (along.max() ?? 0) - left, width: (across.max() ?? 0) - top, angle: angle,
            corner: CGPoint(x: left * cosine - top * sine, y: left * sine + top * cosine))
    }

    private static func area(of loop: [CGPoint]) -> Double {
        var sum = 0.0
        for index in loop.indices {
            let (a, b) = (loop[index], loop[(index + 1) % loop.count])
            sum += a.x * b.y - b.x * a.y
        }
        return abs(sum) / 2
    }

    /// The corners that a rubber band around the points would touch
    private static func hull(of points: [CGPoint]) -> [CGPoint] {
        let sorted = points.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        func half(_ points: some Sequence<CGPoint>) -> [CGPoint] {
            var hull: [CGPoint] = []
            for point in points {
                while hull.count >= 2 {
                    let (a, b) = (hull[hull.count - 2], hull[hull.count - 1])
                    guard (b.x - a.x) * (point.y - a.y) - (b.y - a.y) * (point.x - a.x) <= 0 else { break }
                    hull.removeLast()
                }
                hull.append(point)
            }
            return hull.dropLast()
        }
        return half(sorted) + half(sorted.reversed())
    }
}
