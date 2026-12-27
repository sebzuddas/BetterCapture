//
//  DeskCameraYOLOExport.swift
//  BetterCapture
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Makes a folder from the photos of the mat that is ready to train a YOLO model with
nonisolated enum DeskCameraYOLOExport {

    struct Result: Equatable, Sendable {
        let folder: URL
        var trainingCount = 0
        var validationCount = 0
        /// Photos left out because an object has no name
        var unnamedCount = 0
        /// Photos left out because nothing on them was outlined
        var emptyCount = 0

        var count: Int { trainingCount + validationCount }
    }

    /// One in five photos of each name is for validation, rounded up. The second is the first of them,
    /// so that two photos of a name are enough to have both kinds
    private static let validationShare = 0.2
    /// The same grey with which YOLO fills up pictures
    private static let grey = 114.0 / 255

    /// - Returns: What was exported. Nothing is written if no photo can be used
    @concurrent
    static func export(_ dataset: DeskCameraDataset, style: DeskCameraYOLOLabel.Style, at date: Date = .now) async throws -> Result {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HH.mm.ss"
        var result = Result(folder: dataset.folder.appending(path: "exports")
            .appending(path: "yolo-\(style.rawValue)-\(formatter.string(from: date))"))

        let names = dataset.names()
        var records: [DeskCameraPhotoRecord] = []
        for id in dataset.ids() {
            let record = try dataset.record(id: id)
            let objects = record.objects ?? []
            if objects.isEmpty, record.isEmptyMat != true {
                result.emptyCount += 1
            } else if objects.contains(where: { $0.name.map(names.contains) != true }) {
                result.unnamedCount += 1
            } else {
                records.append(record)
            }
        }
        guard !records.isEmpty else { return result }

        do {
            for kind in ["images", "labels"] {
                for split in DeskCameraPhotoRecord.Split.allCases {
                    try FileManager.default.createDirectory(
                        at: result.folder.appending(path: "\(kind)/\(split.rawValue)"), withIntermediateDirectories: true)
                }
            }
            for record in try assignSplits(records, in: dataset) {
                try Task.checkCancellation()
                let split = record.split ?? .train
                try writePhoto(
                    of: record, from: dataset,
                    to: result.folder.appending(path: "images/\(split.rawValue)/\(record.id).jpg"))
                let size = CGSize(width: record.photo.width, height: record.photo.height)
                let lines = (record.objects ?? []).compactMap { object -> String? in
                    guard let number = object.name.flatMap(names.firstIndex),
                          let outer = record.measured(object).photoOutline?.outer else { return nil }
                    return DeskCameraYOLOLabel.line(for: outer, number: number, style: style, in: size)
                }
                try Data(lines.map { $0 + "\n" }.joined().utf8)
                    .write(to: result.folder.appending(path: "labels/\(split.rawValue)/\(record.id).txt"))
                if split == .val { result.validationCount += 1 } else { result.trainingCount += 1 }
            }
            try Data(DeskCameraYOLOLabel.dataFile(names: names, style: style).utf8)
                .write(to: result.folder.appending(path: "data.yaml"))
        } catch {
            // Half an export would look like a whole one
            try? FileManager.default.removeItem(at: result.folder)
            throw error
        }
        return result
    }

    /// Decides once for each photo whether it is for training or validation, and remembers it
    private static func assignSplits(
        _ records: [DeskCameraPhotoRecord], in dataset: DeskCameraDataset
    ) throws -> [DeskCameraPhotoRecord] {
        func names(of record: DeskCameraPhotoRecord) -> Set<String> {
            // Photos of the bare mat count as a name of their own
            let names = Set((record.objects ?? []).compactMap(\.name))
            return names.isEmpty ? [""] : names
        }
        var counts: [String: (all: Int, val: Int)] = [:]
        func add(_ record: DeskCameraPhotoRecord) {
            for name in names(of: record) {
                counts[name, default: (0, 0)].all += 1
                if record.split == .val { counts[name, default: (0, 0)].val += 1 }
            }
        }
        for record in records where record.split != nil {
            add(record)
        }
        return try records.map { record in
            guard record.split == nil else { return record }
            var record = record
            // With several names, the rarest needs it most
            let count = names(of: record).map { counts[$0, default: (0, 0)] }.min { $0.all < $1.all } ?? (0, 0)
            let wanted = (Double(count.all + 1) * validationShare).rounded(.up)
            record.split = count.all > 0 && Double(count.val) < wanted ? .val : .train
            add(record)
            try dataset.write(record)
            return record
        }
    }

    /// Copies the photo, with grey over everything beside the mat
    private static func writePhoto(of record: DeskCameraPhotoRecord, from dataset: DeskCameraDataset, to url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(dataset.photoURL(id: record.id) as CFURL, nil),
              let photo = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: photo.width, height: photo.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let picture = CGRect(x: 0, y: 0, width: photo.width, height: photo.height)
        context.setFillColor(red: grey, green: grey, blue: grey, alpha: 1)
        context.fill(picture)

        let mat = DeskCameraMatLayout.standard.outline
        let matCorners = [
            CGPoint(x: mat.minX, y: mat.minY), CGPoint(x: mat.maxX, y: mat.minY),
            CGPoint(x: mat.maxX, y: mat.maxY), CGPoint(x: mat.minX, y: mat.maxY)
        ].map(record.transform.inverse.point)
        // Objects may reach over the mat's edge
        for shape in [matCorners] + (record.objects ?? []).compactMap({ record.measured($0).photoOutline?.outer }) {
            context.saveGState()
            context.addLines(between: shape.map { CGPoint(x: $0.x, y: picture.height - $0.y) })
            context.closePath()
            context.clip()
            context.draw(photo, in: picture)
            context.restoreGState()
        }

        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(
            destination, image, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
