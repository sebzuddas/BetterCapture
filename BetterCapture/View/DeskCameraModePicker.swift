//
//  DeskCameraModePicker.swift
//  BetterCapture
//

import SwiftUI

/// Chooses between normal video and a timelapse, and how fast the timelapse is
struct DeskCameraModePicker: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("Recording", selection: $settings.deskCameraMode) {
                ForEach(DeskCameraMode.allCases, id: \.self) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 12)
            .padding(.vertical, 4)

            if settings.deskCameraMode == .timelapse {
                MenuBarExpandablePicker(
                    name: "Speed",
                    selection: $settings.deskCameraTimelapseSpeed,
                    options: DeskCameraTimelapseSpeed.allCases.map { ($0, $0.label) }
                )

                Text("Timelapses have no sound. Keep the laptop open, since closing the lid can stop the recording.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
        }
    }
}
