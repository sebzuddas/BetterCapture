//
//  DeskCameraYOLOTests.swift
//  BetterCaptureTests
//

import CoreGraphics
import CoreImage
import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraYOLOTests {

    private let square = [CGPoint(x: 100, y: 200), CGPoint(x: 300, y: 200), CGPoint(x: 300, y: 600), CGPoint(x: 100, y: 600)]

    @Test func writesLabels() {
        let size = CGSize(width: 1000, height: 2000)
        #expect(DeskCameraYOLOLabel.line(for: square, number: 2, style: .outlines, in: size)
            == "2 0.100000 0.100000 0.300000 0.100000 0.300000 0.300000 0.100000 0.300000")
        #expect(DeskCameraYOLOLabel.line(for: square, number: 0, style: .boxes, in: size)
            == "0 0.200000 0.200000 0.200000 0.200000")
        // Never outside the photo
        #expect(DeskCameraYOLOLabel.line(for: [CGPoint(x: -5, y: 10), CGPoint(x: 2000, y: 3000)], number: 0, style: .outlines, in: size)
            == "0 0.000000 0.005000 1.000000 1.000000")
    }

    @Test func writesTheDataFile() {
        let text = DeskCameraYOLOLabel.dataFile(names: ["scissors", "3\" pipe"], style: .outlines)
        #expect(text.hasSuffix("""
            train: images/train
            val: images/val
            names:
              0: "scissors"
              1: "3\\" pipe"

            """))
        #expect(text.contains("can't have holes"))
        #expect(!DeskCameraYOLOLabel.dataFile(names: ["a"], style: .boxes).contains("holes"))
    }

    // MARK: - Exporting

    /// A white photo in which the mat lies from (57, 90) to (1416, 1082), 4.5 pixels per millimetre
    private func add(_ number: Int, name: String?, isEmptyMat: Bool = false, to dataset: DeskCameraDataset) throws {
        let id = "2027-01-15-08.00.\(number + 10)"
        for part in ["photos", "records"] {
            try FileManager.default.createDirectory(
                at: dataset.folder.appending(path: part), withIntermediateDirectories: true)
        }
        let size = CGRect(x: 0, y: 0, width: 1530, height: 2720)
        try CIContext().writeJPEGRepresentation(
            of: CIImage(color: .white).cropped(to: size), to: dataset.photoURL(id: id),
            colorSpace: try #require(CGColorSpace(name: CGColorSpace.sRGB)))
        var record = DeskCameraPhotoRecord(
            id: id, takenAt: .now, lens: "main",
            photo: .init(file: "photos/\(id).jpg", width: 1530, height: 2720),
            flat: .init(file: "flat/\(id).png", width: 1515, height: 1105),
            flatPixelsPerMillimetre: 5, flatOrigin: [-13, -15],
            photoToMat: [[1 / 4.5, 0, -25], [0, 1 / 4.5, -35], [0, 0, 1]],
            measuredWith: .grid, averageError: 0.1, markers: [:])
        record.isEmptyMat = isEmptyMat ? true : nil
        record.objects = []
        if !isEmptyMat {
            // Reaches 10 mm over the mat's left edge
            var object = DeskCameraObject(outline: DeskCameraOutline(outer: [
                CGPoint(x: -22.5, y: 50), CGPoint(x: 60, y: 50), CGPoint(x: 60, y: 80), CGPoint(x: -22.5, y: 80)
            ]))
            object.name = try name.map(dataset.add)
            record.objects = [record.measured(object)]
        }
        try dataset.write(record)
    }

    private func withDataset(_ work: @Sendable (DeskCameraDataset) async throws -> Void) async throws {
        let folder = URL.temporaryDirectory.appending(path: "DeskCameraYOLOTests.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try await work(DeskCameraDataset(folder: folder))
    }

    private func files(_ folder: URL, _ path: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: path).path(percentEncoded: false)).sorted()
    }

    @Test func exportsWhatIsLabelled() async throws {
        try await withDataset { dataset in
            for number in 0..<7 { try add(number, name: "pen", to: dataset) }
            try add(7, name: nil, to: dataset)
            try add(8, name: "awl", to: dataset)
            try add(9, name: nil, isEmptyMat: true, to: dataset)
            // Nothing found and nothing said about it, such as a hand
            var hand = try dataset.record(id: "2027-01-15-08.00.19")
            hand.isEmptyMat = nil
            try dataset.write(hand)

            let result = try await DeskCameraYOLOExport.export(dataset, style: .outlines)
            #expect(result.unnamedCount == 1 && result.emptyCount == 1)
            #expect(result.trainingCount == 6 && result.validationCount == 2)
            for split in ["train", "val"] {
                let images = try files(result.folder, "images/\(split)").map { $0.dropLast(4) }
                #expect(try files(result.folder, "labels/\(split)").map { $0.dropLast(4) } == images)
            }
            // The second and the sixth pen
            #expect(try files(result.folder, "images/val") == ["2027-01-15-08.00.11.jpg", "2027-01-15-08.00.15.jpg"])
            #expect(try String(contentsOf: result.folder.appending(path: "labels/train/2027-01-15-08.00.18.txt"), encoding: .utf8)
                .hasPrefix("1 "))

            // Deleting a photo or taking another moves none to the other side
            try FileManager.default.removeItem(at: dataset.recordURL(id: "2027-01-15-08.00.10"))
            try add(20, name: "pen", to: dataset)
            let later = try await DeskCameraYOLOExport.export(dataset, style: .boxes, at: .now + 5)
            #expect(try files(later.folder, "images/val") == ["2027-01-15-08.00.11.jpg", "2027-01-15-08.00.15.jpg"])
        }
    }

    @Test func paintsOverEverythingBesideTheMat() async throws {
        try await withDataset { dataset in
            try add(0, name: "pen", to: dataset)
            try add(1, name: nil, isEmptyMat: true, to: dataset)
            let result = try await DeskCameraYOLOExport.export(dataset, style: .outlines)
            func brightness(_ id: String, _ x: Int, _ y: Int) throws -> Int {
                let image = try #require(CIImage(contentsOf: result.folder.appending(path: "images/train/\(id).jpg")))
                var pixel = [UInt8](repeating: 0, count: 4)
                CIContext().render(
                    image, toBitmap: &pixel, rowBytes: 4,
                    bounds: CGRect(x: x, y: Int(image.extent.height) - 1 - y, width: 1, height: 1),
                    format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
                return Int(pixel[0])
            }
            let (pen, empty) = ("2027-01-15-08.00.10", "2027-01-15-08.00.11")
            for id in [pen, empty] {
                #expect(try brightness(id, 700, 500) > 250)
                #expect(try abs(brightness(id, 700, 1200) - 114) < 4)
                #expect(try abs(brightness(id, 1500, 500) - 114) < 4)
            }
            // The object beyond the mat's edge stays
            #expect(try brightness(pen, 30, 440) > 250)
            #expect(try abs(brightness(empty, 30, 440) - 114) < 4)
            #expect(try String(contentsOf: result.folder.appending(path: "labels/train/\(empty).txt"), encoding: .utf8).isEmpty)
        }
    }

    @Test func exportsNothingWithoutNames() async throws {
        try await withDataset { dataset in
            try add(0, name: nil, to: dataset)
            let result = try await DeskCameraYOLOExport.export(dataset, style: .outlines)
            #expect(result.count == 0)
            #expect(!FileManager.default.fileExists(atPath: result.folder.path(percentEncoded: false)))
        }
    }
}
