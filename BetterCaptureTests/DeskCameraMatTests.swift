//
//  DeskCameraMatTests.swift
//  BetterCaptureTests
//

import AppKit
import CAprilTag
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import QuartzCore
import Testing
@testable import BetterCapture

struct DeskCameraMatTests {

    private let layout = DeskCameraMatLayout.standard

    /// The markers of a mat whose grid begins at the given place, 4.5 pixels per millimetre
    private func markers(x: Double = 1300, y: Double = 600, angle: Double = 0, ids: [Int] = [0, 1, 2, 3]) -> DeskCameraMarkers {
        var markers = DeskCameraMarkers()
        for id in ids {
            markers.corners[id] = layout.corners[id]?.map { corner in
                CGPoint(
                    x: x + 4.5 * (cos(angle) * corner.x - sin(angle) * corner.y),
                    y: y + 4.5 * (sin(angle) * corner.x + cos(angle) * corner.y)
                )
            }
        }
        return markers
    }

    // MARK: - Finding

    /// A photo of the real mat, taken by the phone, with everything around it painted over
    @Test func findsTheRealMat() throws {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: "DeskCameraMat", withExtension: "jpg"))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(
            nil, image.width, image.height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, nil, &pixels)
        let buffer = try #require(pixels)
        CVPixelBufferLockBaseAddress(buffer, [])
        let context = CGContext(
            data: CVPixelBufferGetBaseAddressOfPlane(buffer, 0), width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(buffer, 0),
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        CVPixelBufferUnlockBaseAddress(buffer, [])

        let finder = try #require(CAprilTagFinderCreate())
        defer { CAprilTagFinderDestroy(finder) }
        let markers = DeskCameraMarkerFinder.markers(in: buffer, with: finder)
        #expect(markers.corners.keys.sorted() == [0, 1, 2, 3])

        // About 4.5 pixels per millimetre, measured in the trial
        let pose = try #require(DeskCameraMatPose(markers: markers, layout: layout))
        #expect(abs(pose.scale - 4.5) < 0.1)
        for (id, corners) in markers.corners {
            for (found, known) in zip(corners, layout.corners[id] ?? []) {
                let expected = pose.point(at: known)
                #expect(hypot(found.x - expected.x, found.y - expected.y) / pose.scale < 4)
            }
        }
    }

    @Test(arguments: [[0, 1, 2, 3], [0, 2], [2, 3]])
    func placesTheMatFromTwoMarkers(ids: [Int]) throws {
        let pose = try #require(DeskCameraMatPose(markers: markers(angle: 0.3, ids: ids), layout: layout))
        #expect(abs(pose.scale - 4.5) < 0.001)
        #expect(abs(pose.angle - 0.3) < 0.001)
        #expect(abs(pose.point(at: .zero).x - 1300) < 0.01)
    }

    @Test func rejectsTooFewOrMisplacedMarkers() {
        #expect(DeskCameraMatPose(markers: markers(ids: [1]), layout: layout) == nil)
        var wrong = markers(ids: [0, 1, 2])
        wrong.corners[3] = wrong.corners[1]
        #expect(DeskCameraMatPose(markers: wrong, layout: layout) == nil)
    }

    // MARK: - Framing

    @Test(arguments: 0..<4, [0.0, 0.2, 1.5])
    func isAlwaysNineBySixteen(quarterTurns: Int, angle: Double) throws {
        let pose = try #require(DeskCameraMatPose(markers: markers(angle: angle), layout: layout))
        let frame = DeskCameraMatFrame.around(pose.outline(of: layout), buffer: 60, quarterTurns: quarterTurns)
        let ratio = frame.rect.width / frame.rect.height
        #expect(abs((quarterTurns.isMultiple(of: 2) ? ratio : 1 / ratio) - 9.0 / 16) < 0.0001)
        #expect(CGRect(origin: .zero, size: DeskCameraMarkers.pictureSize).insetBy(dx: -0.01, dy: -0.01).contains(frame.rect))
    }

    @Test func leavesTheBufferOnTheTightSide() throws {
        let outline = try #require(DeskCameraMatPose(markers: markers(), layout: layout)).outline(of: layout)
        let frame = DeskCameraMatFrame.around(outline, buffer: 67.5, quarterTurns: 3)
        #expect(abs(frame.buffer(around: outline) - 67.5) < 0.01)
        #expect(frame.hint == nil)
    }

    /// The picture's left is the bottom of a view turned by 270 degrees
    @Test(arguments: [(0, DeskCameraMatFrame.Hint.right), (1, .down), (2, .left), (3, .up)])
    func saysWhereToMoveTheMat(quarterTurns: Int, hint: DeskCameraMatFrame.Hint) {
        let corners = [CGPoint(x: -400, y: 900), CGPoint(x: 0, y: 900), CGPoint(x: 0, y: 1200), CGPoint(x: -400, y: 1200)]
        let frame = DeskCameraMatFrame.around(corners, buffer: 60, quarterTurns: quarterTurns)
        #expect(frame.rect.minX == 0)
        #expect(frame.hint == hint)
    }

    @Test func turnsPositionsWithTheView() {
        let frame = DeskCameraMatFrame(rect: CGRect(x: 100, y: 100, width: 1600, height: 900))
        #expect(frame.position(of: CGPoint(x: 100, y: 100), quarterTurns: 0) == CGPoint(x: 0, y: 0))
        #expect(frame.position(of: CGPoint(x: 100, y: 100), quarterTurns: 1) == CGPoint(x: 1, y: 0))
        #expect(frame.position(of: CGPoint(x: 100, y: 100), quarterTurns: 3) == CGPoint(x: 0, y: 1))
    }

    /// The overlay and the picture are placed separately, so they have to agree
    @MainActor
    @Test(arguments: 0..<4)
    func picturePlacementMatchesTheOverlay(quarterTurns: Int) throws {
        let outline = try #require(DeskCameraMatPose(markers: markers(), layout: layout)).outline(of: layout)
        let frame = DeskCameraMatFrame.around(outline, buffer: 60, quarterTurns: quarterTurns)
        let view = DeskCameraLayerView()
        view.frame = CGRect(x: 0, y: 0, width: 360, height: 640)
        view.quarterTurns = quarterTurns
        view.pictureFrame = frame.rect
        view.layout()

        let picture = DeskCameraMarkers.pictureSize
        let size = view.displayLayer.bounds.size
        for corner in outline {
            // Both layers' y-axes point up
            let onLayer = CGPoint(x: corner.x / picture.width * size.width, y: (1 - corner.y / picture.height) * size.height)
            let onView = view.displayLayer.convert(onLayer, to: view.layer)
            let expected = frame.position(of: corner, quarterTurns: quarterTurns)
            #expect(abs(onView.x - expected.x * 360) < 0.01)
            #expect(abs(640 - onView.y - expected.y * 640) < 0.01)
        }
    }

    // MARK: - Following

    @Test func ignoresSmallMovements() {
        var tracker = DeskCameraMatTracker(quarterTurns: 3)
        tracker.update(with: markers(), buffer: 15, at: 0)
        let start = tracker.view.frame
        for step in 1...60 {
            // 4 mm to and fro
            tracker.update(with: markers(x: 1300 + (step.isMultiple(of: 2) ? 9 : -9)), buffer: 15, at: Double(step) / 15)
        }
        #expect(tracker.view.frame == start)
    }

    @Test func followsAPushWithinASecond() throws {
        var tracker = DeskCameraMatTracker(quarterTurns: 3)
        tracker.update(with: markers(), buffer: 15, at: 0)
        let start = tracker.view.frame.rect

        // 5 cm
        tracker.update(with: markers(x: 1525), buffer: 15, at: 1.0 / 15)
        let first = tracker.view.frame.rect.minX - start.minX
        #expect(first > 0 && first < 150)
        for step in 2...15 {
            tracker.update(with: markers(x: 1525), buffer: 15, at: Double(step) / 15)
        }
        #expect(abs(tracker.view.frame.rect.minX - start.minX - 225) < 5)
        #expect(abs(tracker.view.frame.rect.width - start.width) < 0.001)
        #expect(abs(try #require(tracker.view.buffer) - 15) < 1)
    }

    @Test func holdsWhileTheMatIsHidden() {
        var tracker = DeskCameraMatTracker(quarterTurns: 3)
        tracker.update(with: DeskCameraMarkers(), buffer: 15, at: 0)
        #expect(tracker.view.message == .searching)
        #expect(tracker.view.frame == .whole(quarterTurns: 3))

        tracker.update(with: markers(), buffer: 15, at: 1)
        let frame = tracker.view.frame
        #expect(tracker.view.message == nil)
        tracker.update(with: markers(ids: [2]), buffer: 15, at: 2)
        #expect(tracker.view.frame == frame)
        #expect(tracker.view.message == .hidden)
        #expect(tracker.view.buffer == nil)
    }
}

/// Finds the test bundle
private final class BundleToken {}
