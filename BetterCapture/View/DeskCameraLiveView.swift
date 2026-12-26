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

    func makeNSView(context: Context) -> DeskCameraLayerView {
        let view = DeskCameraLayerView()
        preview.attach(view.displayLayer)
        return view
    }

    func updateNSView(_ nsView: DeskCameraLayerView, context: Context) {
        nsView.quarterTurns = quarterTurns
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

    init() {
        super.init(frame: .zero)
        displayLayer.videoGravity = .resizeAspect
        wantsLayer = true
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
        CATransaction.setDisableActions(true)
        displayLayer.bounds.size = isSideways ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        displayLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        // The layer's y-axis points up, so clockwise is a negative angle
        displayLayer.setAffineTransform(CGAffineTransform(rotationAngle: -CGFloat(quarterTurns) * .pi / 2))
        CATransaction.commit()
    }
}
