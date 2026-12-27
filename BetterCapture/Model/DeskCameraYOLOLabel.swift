//
//  DeskCameraYOLOLabel.swift
//  BetterCapture
//

import CoreGraphics
import Foundation

/// Describes objects the way Ultralytics' YOLO models are trained
nonisolated enum DeskCameraYOLOLabel {

    enum Style: String, CaseIterable, Sendable {
        case outlines
        case boxes
    }

    /// One line of a label file. Holes can't be described, so only the outer edge counts.
    /// - Parameters:
    ///   - outer: The object's edge, in photo pixels
    ///   - number: The name's place in the list, counting from zero
    static func line(for outer: [CGPoint], number: Int, style: Style, in size: CGSize) -> String {
        let points = outer.map { point in
            CGPoint(x: min(max(point.x / size.width, 0), 1), y: min(max(point.y / size.height, 0), 1))
        }
        let values: [Double] = switch style {
        case .outlines:
            points.flatMap { [$0.x, $0.y] }
        case .boxes:
            [CGRect(around: points)].flatMap { [$0.midX, $0.midY, $0.width, $0.height] }
        }
        // Without a locale, so always with a decimal point
        return ([String(number)] + values.map { String(format: "%.6f", $0) }).joined(separator: " ")
    }

    /// The file that training starts from
    static func dataFile(names: [String], style: Style) -> String {
        let list = names.enumerated().map { number, name in
            let quoted = name.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"")
            return "  \(number): \"\(quoted)\""
        }
        return """
            # Made by BetterCapture Desk, for training with Ultralytics YOLO (\(style == .outlines ? "segment" : "detect")).
            # Everything outside the cutting mat is grey, since objects there have no labels.
            \(style == .outlines ? "# YOLO outlines can't have holes, so holes count as part of the object.\n" : "")\
            train: images/train
            val: images/val
            names:
            \(list.joined(separator: "\n"))

            """
    }
}
