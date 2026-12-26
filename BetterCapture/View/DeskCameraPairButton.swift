//
//  DeskCameraPairButton.swift
//  BetterCapture
//

import SwiftUI

/// Starts or stops the screen and desk recordings together. Hidden while only one of them runs.
struct DeskCameraPairButton: View {
    let viewModel: DeskCameraPairViewModel
    /// Closes the menu, so it isn't in the screen recording
    let dismissMenu: () -> Void

    var body: some View {
        if viewModel.areBothRecording {
            MenuBarActionButton(title: "Stop Both", systemImage: "stop.circle", accentColor: .red) {
                Task { await viewModel.stopBoth() }
            }
        } else if viewModel.areBothIdle {
            MenuBarActionButton(
                title: "Record Both",
                systemImage: "record.circle",
                accentColor: .green,
                isDisabled: viewModel.unavailableReason != nil
            ) {
                Task {
                    await viewModel.startBoth()
                    dismissMenu()
                }
            }

            if let reason = viewModel.unavailableReason {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            }
        }
    }
}
