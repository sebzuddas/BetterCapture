//
//  DeskCameraPhotoTests.swift
//  BetterCaptureTests
//

import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraPhotoTests {

    /// The real mat, photographed by the phone at 4K, or drawn over
    private func still(drawing: (CGContext) -> Void = { _ in }) throws -> DeskCameraStill {
        let url = try #require(Bundle(for: PhotoBundleToken.self).url(forResource: "DeskCameraMat", withExtension: "jpg"))
        let image = try #require(CIImage(contentsOf: url))
        let context = CIContext()
        let picture = try #require(context.createCGImage(image, from: image.extent))
        let size = DeskCameraMarkers.pictureSize
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let canvas = try #require(CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        canvas.interpolationQuality = .high
        canvas.draw(picture, in: CGRect(origin: .zero, size: size))
        // From here on, count from the top like everything else
        canvas.translateBy(x: 0, y: size.height)
        canvas.scaleBy(x: 1, y: -1)
        drawing(canvas)

        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(
            nil, Int(size.width), Int(size.height), kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixels)
        let buffer = try #require(pixels)
        context.render(CIImage(cgImage: try #require(canvas.makeImage())), to: buffer)
        return DeskCameraStill(pixels: buffer, luma: try #require(DeskCameraLuma(buffer)))
    }

    private let frame = CGRect(x: 800, y: 300, width: 2400, height: 1350)

    // MARK: - Measuring

    @Test func fitsATransform() throws {
        let from = [CGPoint(x: 100, y: 200), CGPoint(x: 3000, y: 250), CGPoint(x: 2900, y: 1900), CGPoint(x: 150, y: 2000)]
        let to = [CGPoint(x: 0, y: 0), CGPoint(x: 280, y: 0), CGPoint(x: 280, y: 190), CGPoint(x: 0, y: 190)]
        let transform = try #require(DeskCameraTransform(from: from, to: to))
        for (source, target) in zip(from, to) {
            let there = transform.point(at: source)
            #expect(hypot(there.x - target.x, there.y - target.y) < 1e-6)
            let back = transform.inverse.point(at: target)
            #expect(hypot(back.x - source.x, back.y - source.y) < 1e-6)
        }
        #expect(DeskCameraTransform(from: Array(repeating: .zero, count: 4), to: to) == nil)
    }

    /// The markers were printed 30 mm wide, which nothing here takes for granted.
    /// The test picture has half the phone's detail, so its edges are less exact.
    @Test func measuresTheMarkersWithTheGrid() async throws {
        let photo = try await DeskCameraPhoto.measured(still(), frame: frame, quarterTurns: 3, layout: .standard)
        #expect(photo.measuredWith == .grid)
        #expect(photo.averageError < 0.3)
        for corners in photo.layout.corners.values {
            for (a, b) in zip(corners, corners.dropFirst() + corners.prefix(1)) {
                #expect(abs(hypot(a.x - b.x, a.y - b.y) - 30) < 0.8)
            }
        }
    }

    @Test func measuresAMarkerThatMovedAgain() async throws {
        let still = try still()
        let expected = try await DeskCameraPhoto.measured(still, frame: frame, quarterTurns: 3, layout: .standard).layout
        var moved = DeskCameraMatLayout.standard
        moved.corners[2] = moved.corners[2]?.map { CGPoint(x: $0.x + 8, y: $0.y) }
        let layout = try await DeskCameraPhoto.measured(still, frame: frame, quarterTurns: 3, layout: moved).layout
        for (id, corners) in layout.corners {
            for (found, known) in zip(corners, expected.corners[id] ?? []) {
                #expect(hypot(found.x - known.x, found.y - known.y) < 0.1)
            }
        }
    }

    /// Covers everything between the markers
    @Test func usesTheMarkersWhenTheGridIsCovered() async throws {
        let markers = DeskCameraMarkerFinder.markers(in: try still().pixels)
        let still = try still { context in
            for x in stride(from: 0.0, to: 3840, by: 20) {
                for y in stride(from: 0.0, to: 2160, by: 20) {
                    let isMarker = markers.corners.values.contains { corners in
                        let (xs, ys) = (corners.map(\.x), corners.map(\.y))
                        return CGRect(x: xs.min() ?? 0, y: ys.min() ?? 0, width: 150, height: 150)
                            .insetBy(dx: -45, dy: -45).contains(CGPoint(x: x, y: y))
                    }
                    if !isMarker {
                        context.setFillColor(gray: 0.4, alpha: 1)
                        context.fill(CGRect(x: x, y: y, width: 20, height: 20))
                    }
                }
            }
        }
        let photo = try await DeskCameraPhoto.measured(still, frame: frame, quarterTurns: 3, layout: .standard)
        #expect(photo.measuredWith == .markers)
        #expect(photo.layout == .standard)

        var moved = DeskCameraMatLayout.standard
        moved.corners[2] = moved.corners[2]?.map { CGPoint(x: $0.x + 8, y: $0.y) }
        await #expect(throws: DeskCameraPhotoError.markersMoved) {
            try await DeskCameraPhoto.measured(still, frame: frame, quarterTurns: 3, layout: moved)
        }
    }

    @Test func needsThreeMarkers() async throws {
        let still = try still { context in
            context.setFillColor(gray: 0.4, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 1920, height: 2160))
        }
        await #expect(throws: DeskCameraPhotoError.tooFewMarkers) {
            try await DeskCameraPhoto.measured(still, frame: frame, quarterTurns: 3, layout: .standard)
        }
    }

    @Test func noticesMovementButNotBrightness() throws {
        let mat = CGRect(x: 1300, y: 500, width: 1400, height: 1000)
        let first = try still().luma
        #expect(first.isStill(comparedTo: try still().luma, in: mat))
        // As if the phone had changed its exposure
        let darker = try still { context in
            context.setFillColor(gray: 0, alpha: 0.05)
            context.fill(CGRect(origin: .zero, size: DeskCameraMarkers.pictureSize))
        }
        #expect(first.isStill(comparedTo: darker.luma, in: mat))
        let hand = try still { context in
            context.setFillColor(gray: 0.8, alpha: 1)
            context.fill(CGRect(x: 1500, y: 900, width: 200, height: 200))
        }
        #expect(!first.isStill(comparedTo: hand.luma, in: mat))
        // Beside the mat, movement doesn't matter
        #expect(first.isStill(comparedTo: hand.luma, in: CGRect(x: 1800, y: 500, width: 900, height: 1000)))
    }

    // MARK: - Saving

    @Test(arguments: 0..<4, [CGRect(x: 800.4, y: 300.7, width: 2411.3, height: 1356.4), CGRect(x: 0, y: 0, width: 3840, height: 2160)])
    func cropsToExactlyNineBySixteen(quarterTurns: Int, frame: CGRect) {
        let upright = quarterTurns.isMultiple(of: 2)
        let frame = upright ? CGRect(x: frame.minX, y: 0, width: 1215, height: 2160) : frame
        let crop = DeskCameraPhoto.crop(frame, quarterTurns: quarterTurns)
        let (short, long) = upright ? (crop.width, crop.height) : (crop.height, crop.width)
        #expect(short * 16 == long * 9)
        #expect(crop == crop.integral)
        #expect(short > 1200)
        #expect(CGRect(origin: .zero, size: DeskCameraMarkers.pictureSize).contains(crop))
    }

    /// Draws red spots at known places on the mat, and looks for them in the saved files
    @Test(arguments: 0..<4)
    func savedPicturesAgreeWithTheRecord(quarterTurns: Int) async throws {
        let plain = try await DeskCameraPhoto.measured(still(), frame: frame, quarterTurns: 3, layout: .standard)
        let spots = [CGPoint(x: 100, y: 80), CGPoint(x: 180, y: 120)]
        let still = try still { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            for spot in spots.map(plain.pictureToMat.inverse.point) {
                context.fillEllipse(in: CGRect(x: spot.x - 15, y: spot.y - 15, width: 30, height: 30))
            }
        }
        let frame = quarterTurns.isMultiple(of: 2) ? CGRect(x: 1300, y: 0, width: 1215, height: 2160) : frame
        let photo = try await DeskCameraPhoto.measured(still, frame: frame, quarterTurns: quarterTurns, layout: .standard)
        let folder = URL.temporaryDirectory.appending(path: "DeskCameraPhotoTests.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let dataset = DeskCameraDataset(folder: folder)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let record = try await dataset.save(photo, at: date)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(DeskCameraPhotoRecord.self, from: Data(contentsOf: dataset.recordURL(id: record.id))) == record)
        #expect(record.photo.width * 16 == record.photo.height * 9)

        let saved = try Pixels(dataset.photoURL(id: record.id))
        #expect(saved.width == record.photo.width && saved.height == record.photo.height)
        let flat = try Pixels(dataset.flatURL(id: record.id))
        #expect(flat.width == record.flat.width && flat.height == record.flat.height)
        for spot in spots {
            let onPhoto = photo.photoToMat.inverse.point(at: spot)
            #expect(saved.isRed(at: onPhoto))
            #expect(!saved.isRed(at: CGPoint(x: onPhoto.x + 25, y: onPhoto.y)))
            let onFlat = CGPoint(x: (spot.x - record.flatOrigin[0]) * 5, y: (spot.y - record.flatOrigin[1]) * 5)
            // The spot is about 6.6 mm wide, so these are just inside and just outside of it
            for (dx, dy) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] {
                #expect(flat.isRed(at: CGPoint(x: onFlat.x + dx * 13, y: onFlat.y + dy * 13)))
                #expect(!flat.isRed(at: CGPoint(x: onFlat.x + dx * 21, y: onFlat.y + dy * 21)))
            }
        }

        let second = try await dataset.save(photo, at: date)
        #expect(second.id == record.id + "-2")
    }

    private struct Pixels {
        let width: Int
        let height: Int
        private var bytes: [UInt8]

        init(_ url: URL) throws {
            let image = try #require(CIImage(contentsOf: url))
            (width, height) = (Int(image.extent.width), Int(image.extent.height))
            bytes = [UInt8](repeating: 0, count: width * height * 4)
            CIContext().render(
                image, toBitmap: &bytes, rowBytes: width * 4, bounds: image.extent, format: .RGBA8,
                colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        }

        func isRed(at point: CGPoint) -> Bool {
            let (x, y) = (Int(point.x), Int(point.y))
            guard x >= 0, y >= 0, x < width, y < height else { return false }
            let index = (y * width + x) * 4
            return bytes[index] > 170 && bytes[index + 1] < 90
        }
    }
}

/// Finds the test bundle
private final class PhotoBundleToken {}
