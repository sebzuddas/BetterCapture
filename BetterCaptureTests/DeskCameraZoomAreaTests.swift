//
//  DeskCameraZoomAreaTests.swift
//  BetterCaptureTests
//

import CoreGraphics
import Testing
@testable import BetterCapture

struct DeskCameraZoomAreaTests {

    /// Dragging right by a quarter shows what lies further left on the screen
    @Test(arguments: [
        (0, DeskCameraZoomArea(x: 0.25, y: 0.5)),
        (1, DeskCameraZoomArea(x: 0.5, y: 0.75)),
        (2, DeskCameraZoomArea(x: 0.75, y: 0.5)),
        (3, DeskCameraZoomArea(x: 0.5, y: 0.25))
    ])
    func followsTheTurnedPicture(quarterTurns: Int, expected: DeskCameraZoomArea) {
        let drag = CGSize(width: 0.25, height: 0)
        let area = DeskCameraZoomArea().dragged(by: drag, quarterTurns: quarterTurns)
        #expect(area == expected)
        #expect(DeskCameraZoomArea().shift(to: area, quarterTurns: quarterTurns) == drag)
    }

    @Test func stopsAtTheEdges() {
        let area = DeskCameraZoomArea().dragged(by: CGSize(width: 2, height: -2), quarterTurns: 0)
        #expect(area == DeskCameraZoomArea(x: 0, y: 1))
        #expect(DeskCameraZoomArea().shift(to: area, quarterTurns: 0) == CGSize(width: 0.5, height: -0.5))
    }
}
