//
//  DeskCameraMatTracker.swift
//  BetterCapture
//

import CoreGraphics

/// Turns the markers in each picture into what Mat mode shows
nonisolated struct DeskCameraMatTracker: Sendable {

    /// Smaller changes of the outline are only noise, in pixels
    private static let outlineNoise = 2.0

    private(set) var view: DeskCameraMatView
    private let layout: DeskCameraMatLayout
    private let quarterTurns: Int
    private var follower = DeskCameraMatFollower()

    init(quarterTurns: Int, layout: DeskCameraMatLayout = .standard) {
        self.quarterTurns = quarterTurns
        self.layout = layout
        view = DeskCameraMatView(frame: .whole(quarterTurns: quarterTurns), message: .searching)
    }

    /// - Parameters:
    ///   - buffer: The wanted gap around the mat, in millimetres
    ///   - time: When the picture was taken, in seconds
    mutating func update(with markers: DeskCameraMarkers, buffer: Double, at time: Double) {
        guard let pose = DeskCameraMatPose(markers: markers, layout: layout) else {
            follower.update(wanted: nil, scale: 1, at: time)
            guard let frame = follower.frame else { return }
            view = DeskCameraMatView(frame: frame, message: .hidden)
            return
        }

        let outline = pose.outline(of: layout)
        let wanted = DeskCameraMatFrame.around(outline, buffer: buffer * pose.scale, quarterTurns: quarterTurns)
        follower.update(wanted: wanted, scale: pose.scale, at: time)
        guard let frame = follower.frame else { return }

        let isStill = view.outline.map { old in
            zip(old, outline).allSatisfy { hypot($0.x - $1.x, $0.y - $1.y) < Self.outlineNoise }
        } ?? false
        let shown = isStill ? view.outline ?? outline : outline
        view = DeskCameraMatView(
            frame: frame,
            outline: shown,
            buffer: (frame.buffer(around: shown) / pose.scale).rounded(),
            message: frame.hint.map { .move($0) }
        )
    }
}
