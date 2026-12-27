//
//  DeskCameraReviewView.swift
//  BetterCapture
//

import SwiftUI

/// The window for taking photos of the mat, and for outlining and naming what is on them
struct DeskCameraReviewView: View {
    static let windowID = "deskCameraReview"

    let viewModel: DeskCameraReviewViewModel

    private var camera: DeskCameraViewModel { viewModel.camera }

    var body: some View {
        HStack(spacing: 0) {
            VStack {
                if let image = viewModel.image, let record = viewModel.record {
                    DeskCameraReviewCanvas(viewModel: viewModel, image: image, record: record)
                        .overlay {
                            if viewModel.isFinding { ProgressView() }
                        }
                } else {
                    ContentUnavailableView("No Photos Yet", systemImage: "camera", description: Text("Turn on Mat and take a photo."))
                }
                if let export = viewModel.export {
                    DeskCameraExportSummary(export: export)
                }
                Text(viewModel.message ?? hint)
                    .font(.callout)
                    .foregroundStyle(viewModel.message == nil ? Color.secondary : .orange)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            Form {
                Section {
                    if camera.settings.isDeskCameraMatOn {
                        DeskCameraPicture(viewModel: camera)
                            .frame(maxHeight: 220)
                            .frame(maxWidth: .infinity)
                    } else {
                        Button("Turn On Mat") { camera.setMatOn(true) }
                            .disabled(!camera.canUseMat)
                    }
                    Button(camera.photoStatus == .taking ? "Hold Still…" : "Take Photo", systemImage: "camera") {
                        Task { await camera.takePhoto() }
                    }
                    .keyboardShortcut(.return)
                    .disabled(!camera.canTakePhoto)
                    .help("Command-Return")
                    if case .failed(let error) = camera.photoStatus {
                        Text(error.localizedDescription).foregroundStyle(.orange)
                    }
                }
                if viewModel.objects.isEmpty, let record = viewModel.record, !viewModel.isFinding {
                    Section {
                        Toggle("This is the empty mat", isOn: Binding { record.isEmptyMat == true } set: { viewModel.setEmptyMat($0) })
                            .help("Exports the photo as an example with nothing on it. Only for a mat that is truly empty")
                    }
                }
                if !viewModel.objects.isEmpty {
                    Section("Objects") {
                        ForEach(viewModel.objects) { object in
                            Button {
                                viewModel.select(object.id)
                            } label: {
                                Label(
                                    object.name ?? "No name yet",
                                    systemImage: object.id == viewModel.selectedID ? "largecircle.fill.circle" : "circle"
                                )
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(object.name == nil ? Color.secondary : .primary)
                        }
                    }
                }
                if let object = viewModel.selected {
                    DeskCameraObjectForm(viewModel: viewModel, object: object)
                        .id(object.id)
                }
            }
            .formStyle(.grouped)
            .frame(width: 320)
        }
        .frame(minWidth: 900, minHeight: 560)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button("Previous Photo", systemImage: "chevron.left") { Task { await viewModel.step(by: -1) } }
                    .disabled(!viewModel.canStep(by: -1))
                Button("Next Photo", systemImage: "chevron.right") { Task { await viewModel.step(by: 1) } }
                    .disabled(!viewModel.canStep(by: 1))
            }
            ToolbarItemGroup {
                Toggle("Draw Outline", systemImage: "pencil.and.outline", isOn: isDrawing)
                    .help("Draw an outline by clicking its corners")
                Button("Find Again", systemImage: "sparkle.magnifyingglass") { Task { await viewModel.findObjects() } }
                    .help("Look for all objects again. This replaces the outlines and names on this photo")
                Button("Show in Finder", systemImage: "folder", action: showInFinder)
                    .help("Show the CAD files in the Finder")
                Menu("Export YOLO", systemImage: "square.and.arrow.up") {
                    Button("With Outlines") { Task { await viewModel.exportYOLO(.outlines) } }
                    Button("With Boxes") { Task { await viewModel.exportYOLO(.boxes) } }
                }
                .help("Make a folder from all named photos, ready for training")
                Button("Delete Photo", systemImage: "trash") { Task { await viewModel.trashPhoto() } }
                    .help("Move this photo and its files to the Trash")
            }
        }
        .disabled(viewModel.isFinding || viewModel.isExporting)
        .navigationTitle("Mat Photos")
        .navigationSubtitle(viewModel.position.map { "\($0 + 1) of \(viewModel.ids.count)" } ?? "")
        .task { await viewModel.showNewest() }
        .onAppear { camera.beginViewing() }
        .onDisappear {
            viewModel.commitName()
            camera.endViewing()
        }
        .onChange(of: camera.photoStatus) {
            if case .saved = camera.photoStatus {
                Task { await viewModel.showNewest() }
            }
        }
    }

    private var hint: String {
        if viewModel.drawing != nil { return "Click along the object's edge. Click the first point to finish." }
        return "Drag a point to correct the outline, with Option for that point alone. Drag a box around anything that was missed."
    }

    private var isDrawing: Binding<Bool> {
        Binding { viewModel.drawing != nil } set: { viewModel.setDrawing($0) }
    }

    private func showInFinder() {
        guard let id = viewModel.record?.id else { return }
        let outlines = (try? camera.dataset.outlineURLs(id: id)) ?? []
        NSWorkspace.shared.activateFileViewerSelecting(outlines.isEmpty ? [camera.dataset.photoURL(id: id)] : outlines)
    }
}
