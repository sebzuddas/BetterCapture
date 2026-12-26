//
//  MicrophoneLevelBar.swift
//  BetterCapture
//

import SwiftUI

/// A bar filling from left to right with the level in dBFS, above a labelled scale
struct MicrophoneLevelBar: View {
    let peak: Float
    let heldPeak: Float

    private static let marks: [Float] = [-80, -60, -48, -36, -24, -12, -6, 0]
    private static let zones: [(range: ClosedRange<Float>, color: Color)] = [
        (-80 ... -12, .green), (-12 ... -6, .yellow), (-6...0, .red)
    ]
    private let barHeight: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            func x(_ decibels: Float) -> CGFloat {
                CGFloat(MicrophoneLevel.position(of: decibels)) * size.width
            }

            for zone in Self.zones {
                let start = x(zone.range.lowerBound)
                let track = CGRect(x: start, y: 0, width: x(zone.range.upperBound) - start - 1, height: barHeight)
                context.fill(Path(track), with: .color(.gray.opacity(0.2)))

                let filled = min(x(peak), track.maxX) - start
                if filled > 0 {
                    context.fill(
                        Path(CGRect(x: start, y: 0, width: filled, height: barHeight)), with: .color(zone.color))
                }
            }

            if heldPeak > MicrophoneLevel.minimumDecibels {
                let line = CGRect(x: min(x(heldPeak), size.width - 2), y: 0, width: 2, height: barHeight)
                context.fill(Path(line), with: .style(.primary))
            }

            for mark in Self.marks {
                let label = context.resolve(
                    Text(mark, format: .number).font(.caption2).foregroundStyle(.secondary))
                let width = label.measure(in: size).width
                let center = min(max(x(mark), width / 2), size.width - width / 2)
                context.draw(label, at: CGPoint(x: center, y: barHeight + 1), anchor: .top)
            }
        }
    }
}
