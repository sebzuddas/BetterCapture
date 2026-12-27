//
//  DeskCameraPhotoButton.swift
//  BetterCapture
//

import SwiftUI

/// Takes a measured photo of the mat, and says what became of it
struct DeskCameraPhotoButton: View {
    let viewModel: DeskCameraViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        MenuBarActionButton(
            title: viewModel.photoStatus == .taking ? "Hold Still…" : "Take Photo of the Mat",
            systemImage: "camera",
            accentColor: .blue,
            isDisabled: !viewModel.canTakePhoto
        ) {
            Task { await viewModel.takePhoto() }
        }

        MenuBarActionButton(title: "Outline and Name Photos...", systemImage: "scribble.variable") {
            NSApplication.shared.activate(ignoringOtherApps: true)
            openWindow(id: DeskCameraReviewView.windowID)
        }

        Group {
            switch viewModel.photoStatus {
            case .none, .taking:
                EmptyView()
            case .saved(let url, let reference):
                HStack {
                    Text(reference == .grid ? "Photo saved" : "Photo saved. Grid covered, so slightly less exact")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .buttonStyle(.link)
                }
            case .failed(let error):
                Text(error.localizedDescription)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
    }
}
