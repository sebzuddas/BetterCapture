//
//  DeskCameraDataset.swift
//  BetterCapture
//

import CoreGraphics
import CoreImage
import Foundation
import simd

/// The folder that photos of the mat are kept in
nonisolated struct DeskCameraDataset: Sendable {

    static let flatPixelsPerMillimetre = 5.0

    let folder: URL

    func photoURL(id: String) -> URL { url("photos", "\(id).jpg") }
    func flatURL(id: String) -> URL { url("flat", "\(id).png") }
    func recordURL(id: String) -> URL { url("records", "\(id).json") }

    /// Saves the photo, its flattened copy, and last its record, so that a record's pictures always exist
    @concurrent
    func save(_ photo: DeskCameraPhoto, at date: Date = .now) async throws -> DeskCameraPhotoRecord {
        for name in ["photos", "flat", "records"] {
            try FileManager.default.createDirectory(at: folder.appending(path: name), withIntermediateDirectories: true)
        }
        let id = availableID(for: date)
        let context = CIContext()
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { throw DeskCameraPhotoError.writingFailed }
        let picture = CIImage(cvPixelBuffer: photo.still.pixels)
        // Core Image counts from the bottom
        let height = picture.extent.height

        let crop = CGRect(
            x: photo.crop.minX, y: height - photo.crop.maxY, width: photo.crop.width, height: photo.crop.height)
        let orientation: CGImagePropertyOrientation = [.up, .right, .down, .left][photo.quarterTurns & 3]
        let upright = picture.cropped(to: crop).oriented(orientation)
        try context.writeJPEGRepresentation(
            of: upright.transformed(by: CGAffineTransform(
                translationX: -upright.extent.minX, y: -upright.extent.minY)),
            to: photoURL(id: id), colorSpace: colorSpace,
            options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.95])

        // Whole millimetres around the mat
        let mat = photo.layout.outline.integral
        let scale = Self.flatPixelsPerMillimetre
        let flatSize = CGSize(width: mat.width * scale, height: mat.height * scale)
        func corner(_ x: Double, _ y: Double) -> CIVector {
            let point = photo.pictureToMat.point(at: CGPoint(x: x, y: y))
            return CIVector(x: (point.x - mat.minX) * scale, y: flatSize.height - (point.y - mat.minY) * scale)
        }
        let flat = picture.applyingFilter("CIPerspectiveTransform", parameters: [
            "inputTopLeft": corner(0, 0), "inputTopRight": corner(picture.extent.width, 0),
            "inputBottomLeft": corner(0, height), "inputBottomRight": corner(picture.extent.width, height)
        ])
        try context.writePNGRepresentation(
            of: flat.cropped(to: CGRect(origin: .zero, size: flatSize))
                .composited(over: CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: flatSize))),
            to: flatURL(id: id), format: .RGBA8, colorSpace: colorSpace)

        let toMat = photo.photoToMat.matrix
        let toPhoto = photo.pictureToPhoto
        let record = DeskCameraPhotoRecord(
            id: id,
            takenAt: date,
            lens: DeskCameraLens.main.rawValue,
            photo: .init(file: "photos/\(id).jpg", width: Int(photo.size.width), height: Int(photo.size.height)),
            flat: .init(file: "flat/\(id).png", width: Int(flatSize.width), height: Int(flatSize.height)),
            flatPixelsPerMillimetre: scale,
            flatOrigin: [mat.minX, mat.minY],
            photoToMat: (0..<3).map { row in (0..<3).map { toMat[$0][row] / toMat[2][2] } },
            measuredWith: photo.measuredWith,
            averageError: photo.averageError,
            markers: Dictionary(uniqueKeysWithValues: photo.markers.corners.map { id, corners in
                (String(id), corners.map(toPhoto.point).map { [$0.x, $0.y] })
            })
        )
        try write(record)
        return record
    }

    /// Every photo's id, oldest first
    func ids() -> [String] {
        let files = try? FileManager.default.contentsOfDirectory(
            at: folder.appending(path: "records"), includingPropertiesForKeys: nil)
        return (files ?? []).filter { $0.pathExtension == "json" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func record(id: String) throws -> DeskCameraPhotoRecord {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(DeskCameraPhotoRecord.self, from: Data(contentsOf: recordURL(id: id)))
    }

    /// Saves a photo's objects, and their outlines for CAD
    @concurrent
    func update(_ record: DeskCameraPhotoRecord) async throws {
        var record = record
        record.about = DeskCameraPhotoRecord.explanation
        try write(record)

        let outlines = folder.appending(path: "outlines")
        try FileManager.default.createDirectory(at: outlines, withIntermediateDirectories: true)
        for url in try outlineURLs(id: record.id) {
            try FileManager.default.removeItem(at: url)
        }
        for (index, object) in (record.objects ?? []).enumerated() {
            let name = object.name ?? "unnamed"
            let shape = object.corrected(cameraHeight: record.cameraHeight).straightened
            let fileName = "\(record.id) \(index + 1) \(name.replacing(/[\/:]/, with: "-"))"
            try Data(DeskCameraCADFile.dxf(shape).utf8)
                .write(to: outlines.appending(path: fileName + ".dxf"), options: .atomic)
            try Data(DeskCameraCADFile.scad(shape, name: name, height: object.height).utf8)
                .write(to: outlines.appending(path: fileName + ".scad"), options: .atomic)
        }
    }

    /// A photo's outline files. Ids have no spaces, so a space ends them
    func outlineURLs(id: String) throws -> [URL] {
        let outlines = folder.appending(path: "outlines")
        guard FileManager.default.fileExists(atPath: outlines.path(percentEncoded: false)) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: outlines, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(id + " ") }
    }

    /// Moves everything about a photo to the Trash
    func trash(id: String) throws {
        // The record goes first, since a record's pictures always exist
        for url in [recordURL(id: id), photoURL(id: id), flatURL(id: id)] + (try outlineURLs(id: id))
        where FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
    }

    // MARK: - Names

    private var namesURL: URL { folder.appending(path: "names.txt") }

    /// All names in use. A name's place never changes, since YOLO labels refer to it by number
    func names() -> [String] {
        let text = (try? String(contentsOf: namesURL, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").map(String.init)
    }

    /// Adds a name to the end of the list, unless it is there already
    /// - Returns: The name as it is in the list
    func add(name: String) throws -> String {
        let names = names()
        if let known = names.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { return known }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(((names + [name]).joined(separator: "\n") + "\n").utf8).write(to: namesURL, options: .atomic)
        return name
    }

    /// Saves only the record itself
    func write(_ record: DeskCameraPhotoRecord) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(record).write(to: recordURL(id: record.id), options: .atomic)
    }

    // MARK: - Private

    private func url(_ kind: String, _ file: String) -> URL {
        folder.appending(path: kind).appending(path: file)
    }

    /// The time, with a number behind it if that is taken
    private func availableID(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HH.mm.ss"
        let time = formatter.string(from: date)
        var id = time
        var number = 2
        while FileManager.default.fileExists(atPath: photoURL(id: id).path(percentEncoded: false)) {
            id = "\(time)-\(number)"
            number += 1
        }
        return id
    }
}
