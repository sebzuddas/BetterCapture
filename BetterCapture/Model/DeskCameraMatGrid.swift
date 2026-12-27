//
//  DeskCameraMatGrid.swift
//  BetterCapture
//

import CoreGraphics

/// Lines a picture up with the mat's printed grid.
///
/// The markers were stuck on by hand and may shift, so only the grid knows the true scale.
nonisolated enum DeskCameraMatGrid {

    /// The printed grid, in centimetres
    private static let size = (columns: 28, rows: 19)
    /// The grid's lines are 10 mm apart, so looking further than this would find the wrong one
    private static let searchDistances = [3.5, 1.5, 1]
    private static let step = 0.1
    /// How much brighter than the mat a line has to be, from 0 to 255
    private static let minimumContrast = 12.0
    /// The crossings needed, out of 580, and how far off they may be on average, in millimetres
    private static let minimumCrossings = 200
    private static let maximumError = 0.4

    /// - Returns: The transform from the picture to the mat in millimetres, and its average error,
    ///   or `nil` if too little of the grid can be seen
    static func fit(
        _ luma: DeskCameraLuma, markers: DeskCameraMarkers, layout: DeskCameraMatLayout
    ) -> (transform: DeskCameraTransform, error: Double)? {
        let ids = markers.corners.keys.sorted()
        // Any one marker may have moved, so also start without each of them
        let starts = ([ids] + ids.map { id in ids.filter { $0 != id } }).filter { $0.count >= 3 }
        let best = starts.compactMap { ids -> (transform: DeskCameraTransform, crossings: [Crossing])? in
            let corners = ids.flatMap { markers.corners[$0] ?? [] }
            let known = ids.flatMap { layout.corners[$0] ?? [] }
            guard let start = DeskCameraTransform(from: corners, to: known) else { return nil }
            return fit(luma, startingFrom: start)
        }.max { $0.crossings.count < $1.crossings.count }

        guard let best, best.crossings.count >= minimumCrossings else { return nil }
        let error = best.crossings.map { $0.error(with: best.transform) }.reduce(0, +) / Double(best.crossings.count)
        return error < maximumError ? (best.transform, error) : nil
    }

    private struct Crossing {
        let mat: CGPoint
        let picture: CGPoint

        func error(with transform: DeskCameraTransform) -> Double {
            let point = transform.point(at: picture)
            return hypot(point.x - mat.x, point.y - mat.y)
        }
    }

    /// Improves the transform from picture to mat, using the grid's crossings
    private static func fit(
        _ luma: DeskCameraLuma, startingFrom start: DeskCameraTransform
    ) -> (transform: DeskCameraTransform, crossings: [Crossing])? {
        var transform = start
        var crossings: [Crossing] = []
        for distance in searchDistances {
            let toPicture = transform.inverse
            crossings = (0...size.columns).flatMap { x in (0...size.rows).compactMap { y in
                let mat = CGPoint(x: x * 10, y: y * 10)
                return crossing(near: mat, within: distance, in: luma, toPicture: toPicture)
            } }
            // Twice, since objects and print give false crossings that spoil the first fit
            for _ in 0..<2 {
                guard let fitted = DeskCameraTransform(
                    from: crossings.map(\.picture), to: crossings.map(\.mat)) else { return nil }
                transform = fitted
                let errors = crossings.map { $0.error(with: fitted) }
                let limit = max(3 * errors.sorted()[errors.count / 2], 0.3)
                crossings = zip(crossings, errors).filter { $1 < limit }.map(\.0)
            }
        }
        return (transform, crossings)
    }

    /// Looks for the vertical and the horizontal line through a point of the mat
    private static func crossing(
        near mat: CGPoint, within distance: Double, in luma: DeskCameraLuma, toPicture: DeskCameraTransform
    ) -> Crossing? {
        // Beside the crossing itself, where only one of the lines is
        let along = [-4, -3.5, -3, -2.5, -2, 2, 2.5, 3, 3.5, 4]
        guard let x = line(within: distance, brightness: { offset in
            average(along.map { luma.value(at: toPicture.point(at: CGPoint(x: mat.x + offset, y: mat.y + $0))) })
        }), let y = line(within: distance, brightness: { offset in
            average(along.map { luma.value(at: toPicture.point(at: CGPoint(x: mat.x + $0, y: mat.y + offset))) })
        }) else { return nil }
        return Crossing(mat: mat, picture: toPicture.point(at: CGPoint(x: mat.x + x, y: mat.y + y)))
    }

    private static func average(_ values: [Double?]) -> Double? {
        let known = values.compactMap(\.self)
        return known.count == values.count ? known.reduce(0, +) / Double(known.count) : nil
    }

    /// Finds the centre of a bright line, as an offset in millimetres
    private static func line(within distance: Double, brightness: (Double) -> Double?) -> Double? {
        let offsets = Array(stride(from: -distance, through: distance, by: step))
        let profile = offsets.compactMap(brightness)
        guard profile.count == offsets.count,
              let peak = profile.indices.max(by: { profile[$0] < profile[$1] }) else { return nil }
        let background = profile.sorted()[profile.count / 4]
        guard profile[peak] - background > minimumContrast else { return nil }

        let middle = (profile[peak] + background) / 2
        var (first, last) = (peak, peak)
        while first > 0, profile[first - 1] > middle { first -= 1 }
        while last < profile.count - 1, profile[last + 1] > middle { last += 1 }
        // A line is thin and ends within the search
        guard first > 0, last < profile.count - 1, Double(last - first) * step < 1.5 else { return nil }
        let weights = (first...last).map { profile[$0] - middle }
        let total = weights.reduce(0, +)
        return total > 0 ? zip(first...last, weights).map { offsets[$0] * $1 }.reduce(0, +) / total : nil
    }
}
