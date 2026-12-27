//
//  DeskCameraReviewViewModel.swift
//  BetterCapture
//

import CoreGraphics
import Foundation
import ImageIO
import Observation
import OSLog

/// Outlines and names the objects in photos of the mat. Every change is saved straight away.
@MainActor
@Observable
final class DeskCameraReviewViewModel {

    /// A point of an outline
    struct Handle: Equatable {
        let loop: Int
        let index: Int
    }

    // MARK: - Properties

    private(set) var ids: [String] = []
    private(set) var record: DeskCameraPhotoRecord?
    /// The flattened photo
    private(set) var image: CGImage?
    private(set) var objects: [DeskCameraObject] = []
    private(set) var names: [String] = []
    private(set) var isFinding = false
    private(set) var isExporting = false
    /// What became of the last export
    private(set) var export: DeskCameraYOLOExport.Result?
    private(set) var message: String?
    /// The corners of an outline that is being drawn, in millimetres, or `nil` if none is
    private(set) var drawing: [CGPoint]?
    private(set) var selectedID: DeskCameraObject.ID?
    /// What is typed as the selected object's name, which only counts once it is complete
    var nameDraft = ""

    let camera: DeskCameraViewModel

    @ObservationIgnored private var lastSave: Task<Void, Never>?
    /// The last object's details, which the next photo most likely shares
    @ObservationIgnored private var lastDetails: (name: String, height: Double?, isRound: Bool)?

    /// How far along the outline a dragged point takes its neighbours with it, in millimetres
    private static let dragReach = 8.0

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BetterCapture",
        category: "DeskCameraReviewViewModel"
    )

    init(camera: DeskCameraViewModel) {
        self.camera = camera
    }

    var selected: DeskCameraObject? {
        objects.first { $0.id == selectedID }
    }

    var position: Int? {
        record.flatMap { ids.firstIndex(of: $0.id) }
    }

    // MARK: - Photos

    /// Shows the newest photo
    func showNewest() async {
        ids = camera.dataset.ids()
        names = camera.dataset.names()
        await show(ids.last)
    }

    /// - Parameter offset: How many photos to go forward, or back if negative
    func step(by offset: Int) async {
        guard let position, ids.indices.contains(position + offset) else { return }
        await show(ids[position + offset])
    }

    func canStep(by offset: Int) -> Bool {
        position.map { ids.indices.contains($0 + offset) } ?? false
    }

    /// Moves the photo and everything about it to the Trash
    func trashPhoto() async {
        guard let record, let position else { return }
        // It must not be written again afterwards
        await lastSave?.value
        withOutputFolder { try camera.dataset.trash(id: record.id) }
        ids = camera.dataset.ids()
        nameDraft = ""
        selectedID = nil
        await show(ids.isEmpty ? nil : ids[min(position, ids.count - 1)])
    }

    private func show(_ id: String?) async {
        commitName()
        // Its last changes may belong to the photo that is about to be read
        await lastSave?.value
        (message, drawing, selectedID, nameDraft) = (nil, nil, nil, "")
        (record, image, objects) = (nil, nil, [])
        guard let id else { return }

        withOutputFolder {
            let url = camera.dataset.flatURL(id: id)
            let new = try camera.dataset.record(id: id)
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let picture = CGImageSourceCreateImageAtIndex(
                    source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            (record, image, objects) = (new, picture, new.objects ?? [])
        }
        if let record, record.objects == nil {
            await findObjects()
        } else {
            select(objects.first?.id)
        }
    }

    // MARK: - Finding

    /// Looks for objects in the whole photo, or again in a part of it, given in millimetres
    func findObjects(in area: CGRect? = nil) async {
        guard let record, let image, !isFinding else { return }
        commitName()
        message = nil
        isFinding = true
        defer { isFinding = false }

        let found: [DeskCameraOutline]
        do {
            found = try await DeskCameraOutliner.outlines(in: image, record: record, area: area)
        } catch {
            logger.error("Failed to find outlines: \(error.localizedDescription)")
            message = "Looking for objects failed: \(error.localizedDescription)"
            return
        }
        // Another photo may be showing by now
        guard self.record?.id == record.id else { return }

        guard let area else {
            objects = found.map(DeskCameraObject.init)
            // With several objects, there is no telling which one was meant
            if objects.count == 1, let lastDetails {
                (objects[0].name, objects[0].height, objects[0].isRound) = lastDetails
            }
            if found.isEmpty {
                message = "No objects found. Drag a box around one, or draw its outline."
            }
            select(objects.first?.id)
            save()
            return
        }
        guard let largest = found.first else {
            message = "Nothing found there. Try a larger box, or draw the outline."
            return
        }
        // A better outline of the same object keeps its details
        let replaced = objects.filter { area.contains($0.outline.centre) || largest.contains($0.outline.centre) }
        var object = replaced.first ?? DeskCameraObject(outline: largest)
        object.outline = largest
        objects.removeAll { old in replaced.contains { $0.id == old.id } }
        add(object)
    }

    // MARK: - Exporting

    func exportYOLO(_ style: DeskCameraYOLOLabel.Style) async {
        guard !isExporting else { return }
        commitName()
        (message, export) = (nil, nil)
        isExporting = true
        defer { isExporting = false }
        await lastSave?.value

        let dataset = camera.dataset
        _ = camera.settings.startAccessingOutputDirectory()
        defer { camera.settings.stopAccessingOutputDirectory() }
        do {
            export = try await DeskCameraYOLOExport.export(dataset, style: style)
            // The export noted what each photo is for, which the next change must not undo
            if let id = record?.id { record?.split = try dataset.record(id: id).split }
        } catch {
            report(error)
        }
    }

    // MARK: - Drawing

    func setDrawing(_ isDrawing: Bool) {
        drawing = isDrawing ? [] : nil
        message = nil
    }

    func draw(_ point: CGPoint) {
        drawing?.append(point)
    }

    func finishDrawing() {
        guard let drawing, drawing.count >= 3 else { return }
        self.drawing = nil
        add(DeskCameraObject(outline: DeskCameraOutline(outer: drawing)))
    }

    /// Moves a point of the selected outline, and its neighbours a little less
    func move(_ handle: Handle, to point: CGPoint, from original: DeskCameraOutline, alone: Bool) {
        guard let index = objects.firstIndex(where: { $0.id == selectedID }) else { return }
        var loops = original.loops
        var loop = loops[handle.loop]
        let start = loop[handle.index]
        let (dx, dy) = (point.x - start.x, point.y - start.y)
        for direction in alone ? [] : [1, -1] {
            var (distance, last) = (0.0, start)
            // Half the way round at most, so that no point moves twice
            for step in stride(from: 1, through: (loop.count - 1) / 2, by: 1) {
                let neighbour = (handle.index + direction * step + loop.count) % loop.count
                let old = loop[neighbour]
                distance += hypot(old.x - last.x, old.y - last.y)
                last = old
                guard distance < Self.dragReach else { break }
                let share = (1 + cos(Double.pi * distance / Self.dragReach)) / 2
                loop[neighbour] = CGPoint(x: old.x + dx * share, y: old.y + dy * share)
            }
        }
        loop[handle.index] = point
        loops[handle.loop] = loop
        objects[index].outline = DeskCameraOutline(outer: loops[0], holes: Array(loops.dropFirst()))
    }

    // MARK: - Objects

    func select(_ id: DeskCameraObject.ID?) {
        commitName()
        selectedID = id
        nameDraft = selected?.name ?? ""
    }

    func update(_ change: (inout DeskCameraObject) -> Void) {
        guard let index = objects.firstIndex(where: { $0.id == selectedID }) else { return }
        let old = objects[index]
        change(&objects[index])
        guard objects[index] != old else { return }
        save()
    }

    /// Takes over what was typed as the name
    func commitName() {
        guard let selected else { return }
        let draft = nameDraft.replacing("\n", with: " ").trimmingCharacters(in: .whitespaces)
        guard draft != selected.name ?? "" else { return }
        var name: String?
        if !draft.isEmpty {
            withOutputFolder { name = try camera.dataset.add(name: draft) }
            guard name != nil else { return }
            names = camera.dataset.names()
        }
        nameDraft = name ?? ""
        update { $0.name = name }
    }

    func setName(_ name: String) {
        nameDraft = name
        commitName()
    }

    /// Says whether a photo without objects is meant to show the bare mat
    func setEmptyMat(_ isEmptyMat: Bool) {
        record?.isEmptyMat = isEmptyMat ? true : nil
        save()
    }

    func deleteSelected() {
        guard let selectedID else { return }
        objects.removeAll { $0.id == selectedID }
        self.selectedID = nil
        nameDraft = ""
        select(objects.first?.id)
        save()
    }

    /// Call when a change has been completed
    func save() {
        guard var record else { return }
        objects = objects.map(record.measured)
        record.objects = objects
        if !objects.isEmpty { record.isEmptyMat = nil }
        self.record = record
        if let selected, let name = selected.name {
            lastDetails = (name, selected.height, selected.isRound)
        }

        let (dataset, previous) = (camera.dataset, lastSave)
        lastSave = Task { [record, weak self] in
            // In order, so that an older state never wins
            await previous?.value
            _ = self?.camera.settings.startAccessingOutputDirectory()
            defer { self?.camera.settings.stopAccessingOutputDirectory() }
            do {
                try await dataset.update(record)
            } catch {
                self?.report(error)
            }
        }
    }

    /// Returns once everything is on disk
    func waitUntilSaved() async {
        await lastSave?.value
    }

    // MARK: - Private

    private func add(_ object: DeskCameraObject) {
        objects.append(object)
        objects.sort { $0.outline.area > $1.outline.area }
        select(object.id)
        save()
    }

    private func withOutputFolder(_ work: () throws -> Void) {
        _ = camera.settings.startAccessingOutputDirectory()
        defer { camera.settings.stopAccessingOutputDirectory() }
        do {
            try work()
        } catch {
            report(error)
        }
    }

    private func report(_ error: any Error) {
        logger.error("Dataset error: \(error.localizedDescription)")
        message = error.localizedDescription
    }
}
