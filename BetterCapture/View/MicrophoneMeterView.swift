//
//  MicrophoneMeterView.swift
//  BetterCapture
//

import SwiftUI

/// Shows whether the microphone picks anything up: its level, its spectrum, and a hint while it is silent
struct MicrophoneMeterView: View {
    let microphoneName: String
    let meter: MicrophoneMeter
    /// Dims the meter while a recording is paused
    var isDimmed = false
    var showsAmpHint = true
    let clearClipping: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(microphoneName)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button(action: clearClipping) {
                    Text("CLIP")
                        .bold()
                        .padding(.horizontal, 4)
                        .foregroundStyle(meter.isClipping ? .white : .secondary)
                        .background(meter.isClipping ? .red : .gray.opacity(0.2), in: .rect(cornerRadius: 3))
                }
                .buttonStyle(.plain)
                .disabled(!meter.isClipping)
                .help("Lights up when the sound was too loud. Click to reset.")
                .accessibilityLabel(meter.isClipping ? "Sound was too loud. Reset" : "No clipping")
                Text(levelText)
                    .monospacedDigit()
                    .frame(minWidth: 48, alignment: .trailing)
            }
            .font(.caption)

            Group {
                MicrophoneLevelBar(peak: meter.peak, heldPeak: meter.heldPeak)
                    .frame(height: 24)
                MicrophoneSpectrumView(bands: meter.bands)
                    .frame(height: 44)
            }
            .opacity(isDimmed ? 0.4 : 1)
            .accessibilityHidden(true)

            if meter.isSilent, showsAmpHint, !isDimmed {
                Label("No signal: check the amp", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Microphone level")
        .accessibilityValue(levelText)
    }

    private var levelText: String {
        guard meter.peak >= MicrophoneLevel.minimumDecibels else {
            return "< \(MicrophoneLevel.minimumDecibels.formatted(.number.precision(.fractionLength(0)))) dB"
        }
        return "\(meter.peak.formatted(.number.precision(.fractionLength(0)))) dB"
    }
}
