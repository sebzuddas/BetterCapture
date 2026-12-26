//
//  MicrophoneSpectrumView.swift
//  BetterCapture
//

import SwiftUI

/// Bars for how loud each part of the spectrum is, from low to high frequencies
struct MicrophoneSpectrumView: View {
    /// See ``MicrophoneLevel/bands``
    let bands: [Float]

    private static let levelLines: [Float] = [-60, -40, -20]
    private static let frequencies: [(hertz: Float, label: String)] = [
        (100, "100"), (500, "500"), (1000, "1k"), (5000, "5k"), (10_000, "10k Hz")
    ]
    private let scaleHeight: CGFloat = 13

    var body: some View {
        Canvas { context, size in
            let height = size.height - scaleHeight

            for level in Self.levelLines {
                let y = height * (1 - CGFloat(MicrophoneLevel.position(of: level)))
                context.fill(
                    Path(CGRect(x: 0, y: y, width: size.width, height: 0.5)), with: .color(.gray.opacity(0.4)))
            }

            let step = size.width / CGFloat(MicrophoneLevel.bandCount)
            for (index, level) in bands.enumerated() {
                let barHeight = max(CGFloat(MicrophoneLevel.position(of: level)) * height, 1)
                let bar = CGRect(
                    x: CGFloat(index) * step, y: height - barHeight, width: step - 1, height: barHeight)
                context.fill(Path(bar), with: .style(.primary.opacity(0.7)))
            }

            for frequency in Self.frequencies {
                let label = context.resolve(Text(frequency.label).font(.caption2).foregroundStyle(.secondary))
                let width = label.measure(in: size).width
                let x = CGFloat(MicrophoneLevel.position(ofFrequency: frequency.hertz)) * size.width
                let center = min(max(x, width / 2), size.width - width / 2)
                context.draw(label, at: CGPoint(x: center, y: height + 1), anchor: .top)
            }
        }
    }
}
