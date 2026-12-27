//
//  DeskCameraMatBufferStepper.swift
//  BetterCapture
//

import SwiftUI

/// Chooses how much space the frame leaves around the cutting mat
struct DeskCameraMatBufferStepper: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        Stepper(value: $settings.deskCameraMatBuffer, in: 0...50, step: 5) {
            HStack {
                Text("Space around the mat")
                Spacer()
                Text("\(settings.deskCameraMatBuffer / 10, format: .number.precision(.fractionLength(1))) cm")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }
}
