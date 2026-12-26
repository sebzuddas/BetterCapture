//
//  MenuBarWindowLayout.swift
//  BetterCapture
//

import SwiftUI

/// Makes the menu as tall as its content, or lets it scroll where the screen is too small for that
struct MenuBarWindowLayout: ViewModifier {
    let width: CGFloat

    @State private var contentHeight: CGFloat = 600
    @State private var availableHeight: CGFloat = 600

    func body(content: Content) -> some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }
        }
        // Permanent scroll bars, as with a mouse, would narrow the menu
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: width, height: min(contentHeight, availableHeight))
        .background(MenuBarWindowAnchor(availableHeight: $availableHeight))
    }
}
