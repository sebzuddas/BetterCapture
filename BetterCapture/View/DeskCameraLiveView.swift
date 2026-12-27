//
//  DeskCameraLiveView.swift
//  BetterCapture
//

import AVFoundation
import SwiftUI

/// The phone's live picture, turned in 90-degree steps
struct DeskCameraLiveView: NSViewRepresentable {
    let preview: DeskCameraPreview
    let quarterTurns: Int
    /// The part of the whole picture to show, or `nil` for all of it
    var frame: CGRect?

    func makeNSView(context: Context) -> DeskCameraLayerView {
        let view = DeskCameraLayerView()
        preview.attach(view.displayLayer)
        return view
    }

    func updateNSView(_ nsView: DeskCameraLayerView, context: Context) {
        nsView.quarterTurns = quarterTurns
        nsView.pictureFrame = frame
    }

    static func dismantleNSView(_ nsView: DeskCameraLayerView, coordinator: DeskCameraPreview) {
        coordinator.detach(nsView.displayLayer)
    }

    func makeCoordinator() -> DeskCameraPreview {
        preview
    }
}

/// Hosts the display layer, keeping it as large as the view after turning
final class DeskCameraLayerView: NSView {
    let displayLayer = AVSampleBufferDisplayLayer()

    var quarterTurns = 0 {
        didSet { needsLayout = true }
    }
    /// In pixels of the whole picture
    var pictureFrame: CGRect? {
        didSet {
            guard pictureFrame != oldValue else { return }
            glides = pictureFrame != nil && oldValue != nil
            needsLayout = true
        }
    }
    /// Whether the next layout only follows the frame, which arrives less often than the screen updates
    private var glides = false

    init() {
        super.init(frame: .zero)
        displayLayer.videoGravity = .resizeAspect
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(displayLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()

        let isSideways = !quarterTurns.isMultiple(of: 2)
        CATransaction.begin()
        CATransaction.setDisableActions(!glides)
        CATransaction.setAnimationDuration(1.0 / 15)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
        glides = false

        var size = isSideways ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        var offset = CGSize.zero
        if let frame = pictureFrame {
            // The whole picture is larger than the view, and lies so that the frame fills it
            let picture = DeskCameraMarkers.pictureSize
            let scale = size.width / frame.width
            size = CGSize(width: picture.width * scale, height: picture.height * scale)
            offset = CGSize(
                width: (picture.width / 2 - frame.midX) * scale, height: (picture.height / 2 - frame.midY) * scale
            ).turnedClockwise(quarterTurns: quarterTurns)
        }
        displayLayer.bounds.size = size
        displayLayer.position = CGPoint(x: bounds.midX + offset.width, y: bounds.midY - offset.height)
        // The layer's y-axis points up, so clockwise is a negative angle
        displayLayer.setAffineTransform(CGAffineTransform(rotationAngle: -CGFloat(quarterTurns) * .pi / 2))
        CATransaction.commit()
    }
}
