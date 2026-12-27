//
//  DeskCameraOutliner.swift
//  BetterCapture
//

import CoreGraphics
import CoreImage
import Vision

/// Finds the outlines of objects in a flattened picture of the mat, with Apple's Vision
nonisolated enum DeskCameraOutliner {

    /// Smaller things are dust or noise, in square millimetres
    private static let minimumArea = 40.0
    /// How far an outline may be from the pixels that it follows, in millimetres
    private static let tolerance = 0.15
    /// How much of the mat to show Vision around a box, in millimetres
    private static let surroundings = 12.0
    /// The paper around each marker is about 5 mm wide, plus some room for error
    private static let markerMargin = 7.0

    /// - Parameters:
    ///   - flat: The flattened picture
    ///   - record: What is known about the picture
    ///   - area: The only part to look at, in millimetres, or `nil` for the whole mat
    /// - Returns: The largest object first
    @concurrent
    static func outlines(
        in flat: CGImage, record: DeskCameraPhotoRecord, area: CGRect? = nil
    ) async throws -> [DeskCameraOutline] {
        if let area {
            // Vision needs to see some of the mat around an object
            return try outlines(in: flat, record: record, within: area.insetBy(dx: -surroundings, dy: -surroundings))
                .filter { area.contains($0.centre) }
        }
        // Objects may reach over the grid's edge. Vision sometimes finds in one of the two what it misses in
        // the other, such as clear pens
        let mat = DeskCameraMatLayout.standard.outline.insetBy(dx: 2, dy: 2)
        let onMat = try outlines(in: flat, record: record, within: mat)
        let onGrid = try outlines(in: flat, record: record, within: DeskCameraMatLayout.grid)
        let missed = onGrid.filter { new in
            !onMat.contains { CGRect(around: $0.outer).intersects(CGRect(around: new.outer))
                && ($0.contains(new.centre) || new.contains($0.centre) || new.outer.contains(where: $0.contains)) }
        }
        return (onMat + missed).sorted { $0.area > $1.area }
    }

    private static func outlines(
        in flat: CGImage, record: DeskCameraPhotoRecord, within wanted: CGRect
    ) throws -> [DeskCameraOutline] {
        let scale = record.flatPixelsPerMillimetre
        let origin = CGPoint(x: record.flatOrigin[0], y: record.flatOrigin[1])
        let picture = CGRect(x: 0, y: 0, width: flat.width, height: flat.height)
        let crop = CGRect(
            x: (wanted.minX - origin.x) * scale, y: (wanted.minY - origin.y) * scale,
            width: wanted.width * scale, height: wanted.height * scale
        ).integral.intersection(picture)
        guard crop.width > 10, crop.height > 10, let image = flat.cropping(to: crop) else { return [] }

        let handler = VNImageRequestHandler(cgImage: image)
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        guard let result = request.results?.first else { return [] }
        let mask = CIImage(cvPixelBuffer: try result.generateScaledMaskForImage(
            forInstances: result.allInstances, from: handler))

        // Paint over the markers, and leave a black edge so that every outline closes
        guard let context = CGContext(
            data: nil, width: image.width + 2, height: image.height + 2, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let drawn = CIContext(options: [.workingColorSpace: NSNull()]).createCGImage(
                mask, from: mask.extent, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
        else { return [] }
        context.draw(drawn, in: CGRect(x: 1, y: 1, width: image.width, height: image.height))
        context.setFillColor(gray: 0, alpha: 1)
        for corners in record.markerCornersOnMat {
            let marker = CGRect(around: corners).insetBy(dx: -markerMargin, dy: -markerMargin)
            let left: Double = (marker.minX - origin.x) * scale - crop.minX + 1
            let bottom: Double = (marker.maxY - origin.y) * scale - crop.minY + 1
            context.fill(CGRect(
                x: left, y: Double(context.height) - bottom,
                width: marker.width * scale, height: marker.height * scale))
        }
        guard let cleaned = context.makeImage() else { return [] }

        let contours = VNDetectContoursRequest()
        contours.detectsDarkOnLight = false
        contours.contrastAdjustment = 1
        contours.maximumImageDimension = max(cleaned.width, cleaned.height)
        try VNImageRequestHandler(cgImage: cleaned).perform([contours])

        let size = CGSize(width: cleaned.width, height: cleaned.height)
        func loop(_ contour: VNContour) -> [CGPoint] {
            let points = contour.normalizedPoints.map { point -> CGPoint in
                let x: Double = Double(point.x) * size.width - 1 + crop.minX
                let y: Double = (1 - Double(point.y)) * size.height - 1 + crop.minY
                return CGPoint(x: x / scale + origin.x, y: y / scale + origin.y)
            }
            return simplified(points)
        }
        return (contours.results?.first?.topLevelContours ?? []).map { contour in
            DeskCameraOutline(
                outer: loop(contour),
                holes: contour.childContours.map(loop).filter {
                    $0.count >= 3 && DeskCameraOutline(outer: $0).area > 5
                })
        }
        .filter { $0.outer.count >= 3 && $0.area > minimumArea }
        .sorted { $0.area > $1.area }
    }

    /// Leaves out points that hardly change a closed loop (Douglas-Peucker)
    static func simplified(_ loop: [CGPoint]) -> [CGPoint] {
        guard loop.count > 3, let first = loop.first,
              let farthest = loop.indices.max(by: {
                  hypot(loop[$0].x - first.x, loop[$0].y - first.y) < hypot(loop[$1].x - first.x, loop[$1].y - first.y)
              }) else { return loop }
        return reduced(Array(loop[...farthest])).dropLast() + reduced(Array(loop[farthest...]) + [first]).dropLast()
    }

    private static func reduced(_ line: [CGPoint]) -> [CGPoint] {
        guard line.count > 2, let first = line.first, let last = line.last else { return line }
        let length = hypot(last.x - first.x, last.y - first.y)
        let distances = line.map { point in
            length < 1e-9 ? hypot(point.x - first.x, point.y - first.y)
                : abs((last.x - first.x) * (point.y - first.y) - (last.y - first.y) * (point.x - first.x)) / length
        }
        guard let farthest = distances.indices.max(by: { distances[$0] < distances[$1] }),
              distances[farthest] > tolerance else { return [first, last] }
        return reduced(Array(line[...farthest])).dropLast() + reduced(Array(line[farthest...]))
    }
}
