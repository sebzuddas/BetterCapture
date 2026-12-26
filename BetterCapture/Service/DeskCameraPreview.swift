//
//  DeskCameraPreview.swift
//  BetterCapture
//

import AVFoundation
import Synchronization

/// Hands the phone's frames to the live views, which come and go with the menu and the popup
nonisolated final class DeskCameraPreview: Sendable {

    /// The renderer may be fed from any thread, and is only touched with the lock held
    private struct Target: @unchecked Sendable {
        let renderer: AVSampleBufferVideoRenderer
        /// Pictures build on each other, so showing them has to begin at a key frame
        var needsKeyFrame = true
    }

    private let targets = Mutex<[Target]>([])

    @MainActor
    func attach(_ layer: AVSampleBufferDisplayLayer) {
        let new = Target(renderer: layer.sampleBufferRenderer)
        targets.withLock { $0.append(new) }
    }

    @MainActor
    func detach(_ layer: AVSampleBufferDisplayLayer) {
        let renderer = ObjectIdentifier(layer.sampleBufferRenderer)
        targets.withLock { targets in
            targets.removeAll { ObjectIdentifier($0.renderer) == renderer }
        }
    }

    func show(_ frame: DeskCameraFrame) {
        targets.withLock { targets in
            for index in targets.indices {
                let renderer = targets[index].renderer
                if renderer.status == .failed || renderer.requiresFlushToResumeDecoding {
                    renderer.flush()
                    targets[index].needsKeyFrame = true
                }
                guard frame.isKeyFrame || !targets[index].needsKeyFrame,
                      let sampleBuffer = try? frame.sampleBuffer(at: frame.arrivalTime, showsImmediately: true)
                else { continue }

                renderer.enqueue(sampleBuffer)
                targets[index].needsKeyFrame = false
            }
        }
    }
}
