//
//  DeskCameraClock.swift
//  BetterCapture
//

import Foundation

/// Works out how far the phone's clock is from the Mac's.
///
/// A frame's arrival is late by however long encoding and USB took, which varies. The quickest
/// frames show the difference best, so this keeps the smallest one seen lately. Looking only at
/// recent frames lets it follow two clocks that drift apart during a long recording.
nonisolated struct DeskCameraClock {

    private static let sliceDuration = 1.0
    private static let sliceCount = 20

    /// The smallest difference within each second, oldest first
    private var slices: [(start: Double, smallest: Double)] = []

    /// What to add to a phone time to get the Mac's host time, in seconds. Still includes
    /// the quickest frame's own delay, which doesn't change.
    var offset: Double? {
        slices.map(\.smallest).min()
    }

    mutating func add(phoneTime: Double, arrivalTime: Double) {
        let difference = arrivalTime - phoneTime

        if let last = slices.last, arrivalTime - last.start < Self.sliceDuration {
            slices[slices.count - 1].smallest = min(last.smallest, difference)
        } else {
            slices.append((arrivalTime, difference))
            slices.removeFirst(max(slices.count - Self.sliceCount, 0))
        }
    }
}
