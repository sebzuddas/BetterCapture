//
//  DeskCameraZoomDragArea.swift
//  BetterCapture
//

import SwiftUI

/// Lies over the live picture and moves the zoom when dragged, like a map
struct DeskCameraZoomDragArea: View {
    let viewModel: DeskCameraViewModel
    /// How far the drag shifts the picture, as a share of its size
    @Binding var shift: CGSize

    @State private var size = CGSize.zero

    var body: some View {
        Color.clear
            .contentShape(.rect)
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .gesture(
                DragGesture()
                    .onChanged { value in
                        shift = area.shift(to: target(of: value), quarterTurns: quarterTurns)
                    }
                    .onEnded { value in
                        let target = target(of: value)
                        if target == area {
                            shift = .zero
                        } else {
                            viewModel.moveZoom(to: target)
                        }
                    }
            )
            .pointerStyle(.grabIdle)
            .help("Drag to move the zoom")
    }

    private var area: DeskCameraZoomArea { viewModel.settings.deskCameraZoomArea }
    private var quarterTurns: Int { viewModel.settings.deskCameraQuarterTurns }

    private func target(of value: DragGesture.Value) -> DeskCameraZoomArea {
        area.dragged(
            by: CGSize(width: value.translation.width / size.width, height: value.translation.height / size.height),
            quarterTurns: quarterTurns
        )
    }
}
