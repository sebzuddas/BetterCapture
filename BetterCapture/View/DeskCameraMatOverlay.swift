//
//  DeskCameraMatOverlay.swift
//  BetterCapture
//

import SwiftUI

/// Draws the mat's edge and the gap around it over the live picture. Never part of a recording.
struct DeskCameraMatOverlay: View {
    let mat: DeskCameraMatView
    let quarterTurns: Int

    var body: some View {
        Canvas { context, size in
            guard let outline = mat.outline else { return }
            var path = Path()
            path.addLines(outline.map { corner in
                let position = mat.frame.position(of: corner, quarterTurns: quarterTurns)
                return CGPoint(x: position.x * size.width, y: position.y * size.height)
            })
            path.closeSubpath()
            context.stroke(path, with: .color(.yellow), style: StrokeStyle(lineWidth: 1, dash: [5, 3]))
        }
        .overlay(alignment: .top) {
            if let message = mat.message {
                label(Text(message.text))
            }
        }
        .overlay(alignment: .bottom) {
            if let buffer = mat.buffer {
                label(Text("Buffer \(buffer / 10, format: .number.precision(.fractionLength(1))) cm").monospacedDigit())
            }
        }
        .allowsHitTesting(false)
    }

    private func label(_ text: Text) -> some View {
        text
            .font(.caption)
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.black.opacity(0.6), in: .capsule)
            .padding(6)
    }
}
