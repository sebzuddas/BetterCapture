//
//  DeskCameraPairInfoTests.swift
//  BetterCaptureTests
//

import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraPairInfoTests {

    private func info(screenStart: Double, deskStart: Double) -> DeskCameraPairInfo {
        DeskCameraPairInfo(
            screenURL: URL(filePath: "/tmp/BetterCapture_1.mov"), screenStart: screenStart,
            deskURL: URL(filePath: "/tmp/BetterCapture_Desk_1.mov"), deskStart: deskStart
        )
    }

    @Test func saysWhereTheDeskClipBegins() {
        #expect(info(screenStart: 100, deskStart: 100.8126).deskStartsAtSeconds == 0.813)
        #expect(info(screenStart: 100, deskStart: 99.5).deskStartsAtSeconds == -0.5)
    }

    @Test func savesBesideTheDeskClip() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let original = info(screenStart: 100, deskStart: 101)
        try original.write(besideDeskClip: folder.appending(path: "BetterCapture_Desk_1.mov"))

        let data = try Data(contentsOf: folder.appending(path: "BetterCapture_Desk_1.json"))
        #expect(try JSONDecoder().decode(DeskCameraPairInfo.self, from: data) == original)
    }
}
