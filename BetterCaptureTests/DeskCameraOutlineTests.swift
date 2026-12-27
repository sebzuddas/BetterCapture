//
//  DeskCameraOutlineTests.swift
//  BetterCaptureTests
//

import CoreGraphics
import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraOutlineTests {

    /// 60 x 20 mm with a 10 x 10 mm hole, turned by the given angle
    private func plate(angle: Double = 0) -> DeskCameraOutline {
        func rectangle(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> [CGPoint] {
            [CGPoint(x: x, y: y), CGPoint(x: x + width, y: y),
             CGPoint(x: x + width, y: y + height), CGPoint(x: x, y: y + height)]
        }
        return DeskCameraOutline(outer: rectangle(100, 50, 60, 20), holes: [rectangle(105, 55, 10, 10)]).map {
            CGPoint(x: $0.x * cos(angle) - $0.y * sin(angle), y: $0.x * sin(angle) + $0.y * cos(angle))
        }
    }

    private func makeRecord(id: String = "2027-01-15-08.00.00") -> DeskCameraPhotoRecord {
        // 4.5 pixels per millimetre, so seen from 650 mm
        DeskCameraPhotoRecord(
            id: id, takenAt: Date(timeIntervalSince1970: 1_800_000_000), lens: "main",
            photo: .init(file: "photos/\(id).jpg", width: 1188, height: 2112),
            flat: .init(file: "flat/\(id).png", width: 1515, height: 1105),
            flatPixelsPerMillimetre: 5, flatOrigin: [-13, -15],
            photoToMat: [[1 / 4.5, 0, -10], [0, 1 / 4.5, -20], [0, 0, 1]],
            measuredWith: .grid, averageError: 0.1, markers: [:])
    }

    private func withDataset(_ work: @Sendable (DeskCameraDataset) async throws -> Void) async throws {
        let folder = URL.temporaryDirectory.appending(path: "DeskCameraOutlineTests.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(
            at: folder.appending(path: "records"), withIntermediateDirectories: true)
        try await work(DeskCameraDataset(folder: folder))
    }

    // MARK: - Shapes

    @Test(arguments: [0.0, 0.4, 1.2, 2.9])
    func measuresAtAnyAngle(angle: Double) throws {
        let outline = plate(angle: angle)
        let box = try #require(outline.box)
        #expect(abs(box.length - 60) < 1e-6)
        #expect(abs(box.width - 20) < 1e-6)
        #expect(abs(outline.area - 1100) < 1e-6)

        let straight = outline.straightened
        let bounds = CGRect(around: straight.outer)
        #expect(abs(bounds.minX) < 1e-6 && abs(bounds.maxX - 60) < 1e-6)
        #expect(abs(bounds.minY) < 1e-6 && abs(bounds.maxY - 20) < 1e-6)
    }

    /// Laid straight, with y pointing up, a shape must not become its mirror image
    @Test func doesNotMirrorTheShape() {
        // An L on the mat, where y points down: the short arm goes right at the bottom
        let outline = DeskCameraOutline(outer: [
            CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 50),
            CGPoint(x: 30, y: 50), CGPoint(x: 30, y: 60), CGPoint(x: 0, y: 60)
        ])
        func turn(_ loop: [CGPoint]) -> Double {
            loop.indices.map { index in
                let (a, b) = (loop[index], loop[(index + 1) % loop.count])
                return a.x * b.y - b.x * a.y
            }.reduce(0, +)
        }
        // Flipping the axis turns clockwise into counterclockwise, which keeps the shape as seen
        #expect(turn(outline.outer) * turn(outline.straightened.outer) < 0)
    }

    @Test func leavesOutPointsOnStraightLines() {
        let square = (0..<40).map { step -> CGPoint in
            let along = Double(step % 10)
            return [CGPoint(x: along, y: 0), CGPoint(x: 10, y: along),
                    CGPoint(x: 10 - along, y: 10), CGPoint(x: 0, y: 10 - along)][step / 10]
        }
        #expect(DeskCameraOutliner.simplified(square).count == 4)
    }

    @Test func correctsForHeight() throws {
        let record = makeRecord()
        #expect(abs(record.cameraHeight - 650) < 0.01)

        var object = DeskCameraObject(outline: plate())
        #expect(record.measured(object).length == 60)
        #expect(!record.measured(object).isCorrectedForHeight)
        object.height = 65
        #expect(record.measured(object).length == 54)
        #expect(record.measured(object).isCorrectedForHeight)
        object.isRound = true
        #expect(record.measured(object).length == 57)

        // 4.5 pixels per millimetre, and shifted
        let corner = try #require(record.measured(object).photoOutline?.outer.first)
        #expect(abs(corner.x - 495) < 0.01 && abs(corner.y - 315) < 0.01)
    }

    // MARK: - Files

    @Test func writesClosedLinesForCAD() {
        let dxf = DeskCameraCADFile.dxf(plate())
        #expect(dxf.components(separatedBy: "\nLINE\n").count - 1 == 8)
        #expect(dxf.hasSuffix("0\nENDSEC\n0\nEOF\n"))

        let scad = DeskCameraCADFile.scad(plate(), name: "plate", height: 3.5)
        #expect(scad.contains("paths = [[0, 1, 2, 3], [4, 5, 6, 7]]"))
        #expect(scad.contains("height = 3.5;"))
        #expect(scad.contains("linear_extrude(height) outline();"))
        #expect(!DeskCameraCADFile.scad(plate(), name: "plate", height: nil).contains("linear_extrude"))
    }

    @Test func replacesOnlyItsOwnOutlineFiles() async throws {
        try await withDataset { dataset in
            var first = makeRecord()
            var object = DeskCameraObject(outline: plate())
            object.name = "a/b"
            first.objects = [first.measured(object), first.measured(object)]
            try await dataset.update(first)
            var second = makeRecord(id: first.id + "-2")
            second.objects = [second.measured(object)]
            try await dataset.update(second)
            #expect(try dataset.outlineURLs(id: first.id).count == 4)

            object.name = "plate"
            first.objects = [first.measured(object)]
            try await dataset.update(first)
            #expect(try dataset.outlineURLs(id: first.id).map(\.lastPathComponent).sorted()
                == ["\(first.id) 1 plate.dxf", "\(first.id) 1 plate.scad"])
            #expect(try dataset.outlineURLs(id: second.id).count == 2)
            #expect(dataset.ids() == [first.id, second.id])

            let saved = try dataset.record(id: first.id)
            #expect(saved.objects?.first?.outline == first.objects?.first?.outline)
            #expect(saved.objects?.first?.name == "plate")
        }
    }

    /// Photos taken before there were outlines
    @Test func readsRecordsWithoutObjects() async throws {
        try await withDataset { dataset in
            try await dataset.update(makeRecord())
            #expect(try !String(contentsOf: dataset.recordURL(id: makeRecord().id), encoding: .utf8).contains("\"objects\""))
            #expect(try dataset.record(id: makeRecord().id).objects == nil)
        }
    }

    @Test func namesKeepTheirPlace() async throws {
        try await withDataset { (dataset) async throws in
            #expect(try dataset.add(name: "scissors") == "scissors")
            #expect(try dataset.add(name: "pen") == "pen")
            #expect(try dataset.add(name: "Scissors") == "scissors")
            #expect(try dataset.add(name: "awl") == "awl")
            #expect(dataset.names() == ["scissors", "pen", "awl"])
        }
    }

    // MARK: - Reviewing

    @MainActor
    @Test func findsNamesAndCorrectsAnObject() async throws {
        let folder = URL.temporaryDirectory.appending(path: "DeskCameraReview.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = SettingsStore(defaults: try #require(UserDefaults(suiteName: "DeskCameraReview.\(UUID().uuidString)")))
        settings.setCustomOutputDirectory(folder)
        try #require(settings.outputDirectory.lastPathComponent == folder.lastPathComponent)
        let camera = DeskCameraViewModel(
            settings: settings, notificationService: NotificationService(settings: settings),
            audioLevelMonitor: AudioLevelMonitor(settings: settings), permissionService: PermissionService())

        // The real scissors, 77 mm wide at 10.2 mm high
        let record = makeRecord()
        let flat = camera.dataset.flatURL(id: record.id)
        for part in ["flat", "records"] {
            try FileManager.default.createDirectory(
                at: camera.dataset.folder.appending(path: part), withIntermediateDirectories: true)
        }
        let picture = try #require(Bundle(for: OutlineBundleToken.self).url(forResource: "DeskCameraScissors", withExtension: "jpg"))
        try FileManager.default.copyItem(at: picture, to: flat)
        try await camera.dataset.update(record)

        let review = DeskCameraReviewViewModel(camera: camera)
        await review.showNewest()
        #expect(review.objects.count == 1)
        #expect(review.selected?.outline.holes.count ?? 0 >= 2)

        review.nameDraft = " scissors "
        review.commitName()
        review.update { $0.height = 10.2 }
        let width = try #require(review.selected?.width)
        #expect(abs(width - 77) < 1)
        #expect(review.names == ["scissors"])

        // Dragging a point takes its neighbours along, but nothing far away
        let original = try #require(review.selected?.outline)
        let start = original.outer[0]
        review.move(.init(loop: 0, index: 0), to: CGPoint(x: start.x + 3, y: start.y), from: original, alone: false)
        let moved = try #require(review.selected?.outline.outer)
        #expect(moved[0].x == start.x + 3)
        #expect(moved[moved.count / 2] == original.outer[moved.count / 2])
        #expect(zip(moved, original.outer).filter { $0 != $1 }.count > 1)
        review.move(.init(loop: 0, index: 0), to: CGPoint(x: start.x + 3, y: start.y), from: original, alone: true)
        #expect(zip(review.selected?.outline.outer ?? [], original.outer).filter { $0 != $1 }.count == 1)
        review.save()
        await review.waitUntilSaved()
        let saved = try camera.dataset.record(id: record.id)
        #expect(saved.objects?.first?.name == "scissors")
        #expect(try camera.dataset.outlineURLs(id: record.id).count == 2)

        // Finding it again within a box keeps its name
        await review.findObjects(in: CGRect(x: 20, y: 20, width: 240, height: 150))
        #expect(review.objects.count == 1)
        #expect(review.selected?.name == "scissors")

        // The next photo most likely shows the same thing
        let next = makeRecord(id: "2027-01-15-08.00.05")
        try FileManager.default.copyItem(at: picture, to: camera.dataset.flatURL(id: next.id))
        try await camera.dataset.update(next)
        await review.showNewest()
        #expect(review.position == 1)
        #expect(review.selected?.name == "scissors")
        #expect(review.selected?.height == 10.2)

        review.setDrawing(true)
        for point in [CGPoint(x: 100, y: 150), CGPoint(x: 120, y: 150), CGPoint(x: 120, y: 170)] { review.draw(point) }
        review.finishDrawing()
        #expect(review.objects.count == 2)
        #expect(review.selected?.name == nil)
        review.deleteSelected()
        #expect(review.objects.count == 1)
        await review.step(by: -1)
        #expect(review.position == 0)
        #expect(review.selected?.name == "scissors")
    }
}

/// Finds the test bundle
private final class OutlineBundleToken {}
