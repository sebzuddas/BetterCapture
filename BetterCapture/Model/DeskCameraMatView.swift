//
//  DeskCameraMatView.swift
//  BetterCapture
//

import CoreGraphics

/// What Mat mode shows at the moment
nonisolated struct DeskCameraMatView: Equatable, Sendable {

    enum Message: Equatable, Sendable {
        case searching
        case hidden
        case move(DeskCameraMatFrame.Hint)

        var text: String {
            switch self {
            case .searching: "Looking for the mat's markers"
            case .hidden: "Mat hidden, holding position"
            case .move(let hint): "Move the mat \(hint.rawValue)"
            }
        }
    }

    var frame: DeskCameraMatFrame
    /// The mat's corners in the picture, while it can be seen
    var outline: [CGPoint]?
    /// The smallest gap between the mat and the frame, in whole millimetres, while the mat can be seen
    var buffer: Double?
    var message: Message?
}
