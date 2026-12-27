//
//  DeskCameraLuma.swift
//  BetterCapture
//

import CoreGraphics
import CoreVideo

/// The brightness of a picture
nonisolated struct DeskCameraLuma: Sendable {

    let width: Int
    let height: Int
    private let values: [UInt8]

    /// - Parameter pixels: A picture whose first plane is its brightness
    init?(_ pixels: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pixels, 0) else { return nil }

        let (width, height) = (CVPixelBufferGetWidthOfPlane(pixels, 0), CVPixelBufferGetHeightOfPlane(pixels, 0))
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(pixels, 0)
        values = [UInt8](unsafeUninitializedCapacity: width * height) { buffer, count in
            for row in 0..<height {
                buffer.baseAddress?.advanced(by: row * width).update(
                    from: base.advanced(by: row * bytesPerRow).assumingMemoryBound(to: UInt8.self), count: width)
            }
            count = width * height
        }
        (self.width, self.height) = (width, height)
    }

    /// The brightness between pixels, or `nil` outside the picture
    func value(at point: CGPoint) -> Double? {
        guard point.x >= 0, point.y >= 0, point.x < Double(width - 1), point.y < Double(height - 1) else { return nil }
        let (x, y) = (Int(point.x), Int(point.y))
        let (dx, dy) = (point.x - Double(x), point.y - Double(y))
        let index = y * width + x
        let top = Double(values[index]) * (1 - dx) + Double(values[index + 1]) * dx
        let bottom = Double(values[index + width]) * (1 - dx) + Double(values[index + width + 1]) * dx
        return top * (1 - dy) + bottom * dy
    }

    /// Whether nothing moved in a part of two pictures. Ignores the whole part getting brighter or darker.
    func isStill(comparedTo other: Self, in area: CGRect) -> Bool {
        let pairs = Array(zip(blocks(in: area), other.blocks(in: area)))
        guard !pairs.isEmpty else { return true }
        // The phone keeps adjusting its exposure, which changes bright parts more than dark ones
        let overall = pairs.map { ($0 + 1) / ($1 + 1) }.sorted()[pairs.count / 2]
        return pairs.allSatisfy { abs($0 - $1 * overall) < Self.stillness }
    }

    /// How much the brightness of a block may change in a still picture, from 0 to 255.
    /// Noise and exposure reach about 7 on the real phone, and a moving hand more than 100.
    private static let stillness = 12.0
    private static let blockSize = 60

    /// The average brightness of each block that lies in the area
    private func blocks(in area: CGRect) -> [Double] {
        let size = Self.blockSize
        let area = area.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !area.isEmpty else { return [] }
        return stride(from: Int(area.minY), through: Int(area.maxY) - size, by: size).flatMap { top in
            stride(from: Int(area.minX), through: Int(area.maxX) - size, by: size).map { left in
                var (sum, count) = (0, 0)
                for y in stride(from: top, to: top + size, by: 4) {
                    for x in stride(from: left, to: left + size, by: 4) {
                        sum += Int(values[y * width + x])
                        count += 1
                    }
                }
                return Double(sum) / Double(count)
            }
        }
    }
}
