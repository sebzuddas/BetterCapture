//
//  DeskCameraTransform.swift
//  BetterCapture
//

import CoreGraphics
import simd

/// Maps flat things seen at an angle, such as from the mat's picture to the mat itself
nonisolated struct DeskCameraTransform: Equatable, Sendable {

    let matrix: simd_double3x3

    init(matrix: simd_double3x3) {
        self.matrix = matrix
    }

    /// Finds the transform that fits the pairs best
    /// - Returns: `nil` with fewer than four pairs, or if they lie on a line
    init?(from: [CGPoint], to: [CGPoint]) {
        guard from.count == to.count, from.count >= 4 else { return nil }
        // Similar magnitudes keep the calculation exact
        let (before, after) = (Self.normalising(from), Self.normalising(to))

        // Eight unknowns, solved with least squares
        var rows = [[Double]](repeating: [Double](repeating: 0, count: 9), count: 8)
        for (source, target) in zip(from, to) {
            let (p, q) = (before.point(at: source), after.point(at: target))
            for row in [
                [p.x, p.y, 1, 0, 0, 0, -q.x * p.x, -q.x * p.y, q.x],
                [0, 0, 0, p.x, p.y, 1, -q.y * p.x, -q.y * p.y, q.y]
            ] {
                for i in 0..<8 {
                    for j in 0..<9 { rows[i][j] += row[i] * row[j] }
                }
            }
        }
        for column in 0..<8 {
            guard let pivot = (column..<8).max(by: { abs(rows[$0][column]) < abs(rows[$1][column]) }),
                  abs(rows[pivot][column]) > 1e-9 else { return nil }
            rows.swapAt(column, pivot)
            for row in 0..<8 where row != column {
                let factor = rows[row][column] / rows[column][column]
                for j in column..<9 { rows[row][j] -= factor * rows[column][j] }
            }
        }
        let h = (0..<8).map { rows[$0][8] / rows[$0][$0] }
        let fitted = simd_double3x3(rows: [
            SIMD3(h[0], h[1], h[2]), SIMD3(h[3], h[4], h[5]), SIMD3(h[6], h[7], 1)
        ])
        matrix = after.matrix.inverse * fitted * before.matrix
    }

    var inverse: Self { Self(matrix: matrix.inverse) }

    /// The transform that applies this one first, and then the other
    func followed(by other: Self) -> Self {
        Self(matrix: other.matrix * matrix)
    }

    func point(at point: CGPoint) -> CGPoint {
        let result = matrix * SIMD3(point.x, point.y, 1)
        return CGPoint(x: result.x / result.z, y: result.y / result.z)
    }

    /// Moves the points' centre to zero, at an average distance of about one
    private static func normalising(_ points: [CGPoint]) -> Self {
        let count = Double(points.count)
        let x = points.map(\.x).reduce(0, +) / count
        let y = points.map(\.y).reduce(0, +) / count
        let distance = points.map { hypot($0.x - x, $0.y - y) }.reduce(0, +) / count
        let scale = distance > 0 ? 1 / distance : 1
        return Self(matrix: simd_double3x3(rows: [
            SIMD3(scale, 0, -scale * x), SIMD3(0, scale, -scale * y), SIMD3(0, 0, 1)
        ]))
    }
}
