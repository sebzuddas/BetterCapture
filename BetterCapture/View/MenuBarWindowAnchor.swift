//
//  MenuBarWindowAnchor.swift
//  BetterCapture
//

import AppKit
import SwiftUI

/// Keeps the menu's window right below the menu bar.
///
/// When the menu's content changes its height, the window may grow upwards, off the screen.
struct MenuBarWindowAnchor: NSViewRepresentable {
    /// How tall the window can be on its screen
    @Binding var availableHeight: CGFloat

    func makeNSView(context: Context) -> MenuBarWindowAnchorView {
        MenuBarWindowAnchorView { availableHeight = $0 }
    }

    func updateNSView(_ nsView: MenuBarWindowAnchorView, context: Context) {}
}

/// Watches the window it is in
final class MenuBarWindowAnchorView: NSView {
    private let onAvailableHeightChange: (CGFloat) -> Void
    private var availableHeight: CGFloat?

    init(onAvailableHeightChange: @escaping (CGFloat) -> Void) {
        self.onAvailableHeightChange = onAvailableHeightChange
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        NotificationCenter.default.removeObserver(self)
        guard let window else { return }
        for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification, NSWindow.didBecomeKeyNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(anchor), name: name, object: window)
        }
        anchor()
    }

    @objc private func anchor() {
        guard let window, let screen = window.screen else { return }

        // The visible frame reaches the top of the screen while the menu bar hides itself
        let top = min(screen.visibleFrame.maxY, screen.frame.maxY - NSStatusBar.system.thickness)
        if window.frame.maxY != top {
            window.setFrameTopLeftPoint(CGPoint(x: window.frame.minX, y: top))
        }

        let height = top - screen.visibleFrame.minY
        guard height != availableHeight else { return }
        availableHeight = height
        // This may be called while SwiftUI is laying out the window
        Task { onAvailableHeightChange(height) }
    }
}
