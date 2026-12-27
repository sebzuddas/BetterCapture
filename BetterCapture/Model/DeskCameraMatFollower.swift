//
//  DeskCameraMatFollower.swift
//  BetterCapture
//

import CoreGraphics

/// Moves the frame after the mat, smoothly and without jitter
nonisolated struct DeskCameraMatFollower: Sendable {

    /// Smaller movements of a resting mat are ignored, in millimetres
    private static let deadZone = 5.0
    /// A mat that moves less than this between two pictures has stopped, in millimetres
    private static let restingDistance = 0.5
    /// How long the mat has to rest before the dead zone applies again, in seconds
    private static let restingTime = 0.5
    /// Covers 95% of the way in three times this, in seconds
    private static let glideTime = 0.16

    /// The frame to show now, or `nil` before the mat was first found
    private(set) var frame: DeskCameraMatFrame?
    private var target: DeskCameraMatFrame?
    private var lastWanted: CGRect?
    private var isFollowing = false
    private var lastMovement = 0.0
    private var lastTime = 0.0

    /// Takes the next picture into account
    /// - Parameters:
    ///   - wanted: The best frame for the mat, or `nil` if it can't be seen, which holds the last one
    ///   - scale: Pixels per millimetre
    ///   - time: In seconds
    mutating func update(wanted: DeskCameraMatFrame?, scale: Double, at time: Double) {
        defer { lastTime = time }

        if let wanted {
            if target == nil {
                (frame, target) = (wanted, wanted)
            }
            if let last = lastWanted, last.distance(to: wanted.rect) > Self.restingDistance * scale {
                lastMovement = time
            }
            lastWanted = wanted.rect

            if let target, target.rect.distance(to: wanted.rect) > Self.deadZone * scale {
                if !isFollowing { lastMovement = time }
                isFollowing = true
            } else if time - lastMovement > Self.restingTime {
                isFollowing = false
            }
            if isFollowing { target = wanted }
            target?.hint = wanted.hint
        }

        guard let target, let current = frame else { return }
        // Snap once it can't be seen any more, so that a resting frame is truly still
        if current.rect.distance(to: target.rect) < 0.5 {
            frame = target
        } else {
            let share = 1 - exp(-max(time - lastTime, 0) / Self.glideTime)
            frame = DeskCameraMatFrame(rect: current.rect.moved(towards: target.rect, by: share), hint: target.hint)
        }
    }
}

private nonisolated extension CGRect {

    /// How far the edges are apart at most
    func distance(to other: CGRect) -> Double {
        max(abs(minX - other.minX), abs(minY - other.minY), abs(maxX - other.maxX), abs(maxY - other.maxY))
    }

    func moved(towards other: CGRect, by share: Double) -> CGRect {
        CGRect(
            x: minX + (other.minX - minX) * share, y: minY + (other.minY - minY) * share,
            width: width + (other.width - width) * share, height: height + (other.height - height) * share
        )
    }
}
