//
//  DeskCameraPreview.swift
//  BetterCapture
//

import AVFoundation
import Synchronization

/// Hands the phone's frames to the live view, which comes and goes with the menu
nonisolated final class DeskCameraPreview: Sendable {

    /// The renderer may be fed from any thread, and is only touched with the lock held
    private struct Target: @unchecked Sendable {
        var renderer: AVSampleBufferVideoRenderer?
        /// Pictures build on each other, so showing them has to begin at a key frame
        var needsKeyFrame = true
    }

    private let target = Mutex(Target())

    @MainActor
    func attach(_ layer: AVSampleBufferDisplayLayer) {
        let new = Target(renderer: layer.sampleBufferRenderer)
        target.withLock { $0 = new }
    }

    @MainActor
    func detach(_ layer: AVSampleBufferDisplayLayer) {
        let renderer = ObjectIdentifier(layer.sampleBufferRenderer)
        target.withLock { target in
            // A newer view may already have taken over
            guard target.renderer.map(ObjectIdentifier.init) == renderer else { return }
            target = Target()
        }
    }

    func show(_ frame: DeskCameraFrame) {
        target.withLock { target in
            guard let renderer = target.renderer else { return }

            if renderer.status == .failed || renderer.requiresFlushToResumeDecoding {
                renderer.flush()
                target.needsKeyFrame = true
            }
            guard frame.isKeyFrame || !target.needsKeyFrame,
                  let sampleBuffer = try? frame.sampleBuffer(at: frame.arrivalTime, showsImmediately: true)
            else { return }

            renderer.enqueue(sampleBuffer)
            target.needsKeyFrame = false
        }
    }
}
