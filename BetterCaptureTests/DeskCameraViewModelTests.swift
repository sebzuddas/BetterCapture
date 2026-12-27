//
//  DeskCameraViewModelTests.swift
//  BetterCaptureTests
//

import Foundation
import Synchronization
import Testing
@testable import BetterCapture

@MainActor
struct DeskCameraViewModelTests {

    /// Streams nothing until cancelled, noting which cameras were opened and closed
    private final class FakeLink: DeskCameraLink {
        let events = Mutex<[String]>([])
        let error: DeskCameraError?

        init(error: DeskCameraError? = nil) {
            self.error = error
        }

        func stream(
            _ options: DeskCameraOptions,
            onFrame: @escaping @Sendable (DeskCameraFrame) -> Void
        ) async throws {
            let name = options.lens.rawValue + (options.zoomArea.map { $0 == .init() ? " 2x" : " 2x moved" } ?? "") + (options.isWholePicture ? " mat" : "") + (options.isTorchOn ? " light" : "")
                + (options.encoding.codec == .h264 ? " H.264" : "")
            events.withLock { $0.append("open \(name)") }
            defer { events.withLock { $0.append("close \(name)") } }
            if let error { throw error }
            try await Task.sleep(for: .seconds(60))
        }

        func waitForEvents(count: Int) async throws -> [String] {
            for _ in 0..<200 where events.withLock({ $0.count }) < count {
                try await Task.sleep(for: .milliseconds(10))
            }
            return events.withLock { $0 }
        }
    }

    private func makeSettings() throws -> SettingsStore {
        SettingsStore(defaults: try #require(UserDefaults(suiteName: "DeskCameraViewModelTests.\(UUID().uuidString)")))
    }

    private func makeViewModel(settings: SettingsStore, link: FakeLink) -> DeskCameraViewModel {
        DeskCameraViewModel(
            settings: settings,
            notificationService: NotificationService(settings: settings),
            audioLevelMonitor: AudioLevelMonitor(settings: settings),
            permissionService: PermissionService(),
            link: link
        )
    }

    @Test func streamsOnlyWhileViewed() async throws {
        let link = FakeLink()
        let viewModel = makeViewModel(settings: try makeSettings(), link: link)
        #expect(viewModel.status == .off)

        viewModel.beginViewing()
        #expect(viewModel.status == .connecting)
        #expect(try await link.waitForEvents(count: 1) == ["open main"])

        viewModel.endViewing()
        #expect(viewModel.status == .off)
        #expect(try await link.waitForEvents(count: 2) == ["open main", "close main"])
    }

    @Test func closesOneCameraBeforeOpeningTheOther() async throws {
        let settings = try makeSettings()
        let link = FakeLink()
        let viewModel = makeViewModel(settings: settings, link: link)

        viewModel.beginViewing()
        _ = try await link.waitForEvents(count: 1)
        viewModel.select(.ultrawide)

        #expect(settings.deskCameraLens == .ultrawide)
        #expect(try await link.waitForEvents(count: 3) == ["open main", "close main", "open ultrawide"])
        viewModel.endViewing()
    }

    @Test func zoomAndLightRestartTheCamera() async throws {
        let link = FakeLink()
        let viewModel = makeViewModel(settings: try makeSettings(), link: link)

        viewModel.beginViewing()
        _ = try await link.waitForEvents(count: 1)
        viewModel.setZoomed(true)
        #expect(try await link.waitForEvents(count: 3) == ["open main", "close main", "open main 2x"])
        viewModel.setTorchOn(true)
        #expect(try await link.waitForEvents(count: 5).suffix(2) == ["close main 2x", "open main 2x light"])
        viewModel.endViewing()
    }

    @Test func changingTheCodecRestartsTheCamera() async throws {
        let settings = try makeSettings()
        let link = FakeLink()
        let viewModel = makeViewModel(settings: settings, link: link)

        viewModel.beginViewing()
        _ = try await link.waitForEvents(count: 1)
        settings.videoCodec = .h264
        #expect(try await link.waitForEvents(count: 3) == ["open main", "close main", "open main H.264"])
        viewModel.endViewing()
    }

    @Test func matReplacesZoomAndNeedsTheMainCamera() async throws {
        let settings = try makeSettings()
        let link = FakeLink()
        let viewModel = makeViewModel(settings: settings, link: link)
        settings.isDeskCameraZoomed = true

        viewModel.beginViewing()
        _ = try await link.waitForEvents(count: 1)
        viewModel.setMatOn(true)
        #expect(!settings.isDeskCameraZoomed)
        #expect(try await link.waitForEvents(count: 3).last == "open main mat")
        #expect(viewModel.mat?.message == .searching)

        viewModel.select(.ultrawide)
        #expect(!settings.isDeskCameraMatOn)
        #expect(!viewModel.canUseMat)
        #expect(try await link.waitForEvents(count: 5).last == "open ultrawide")
        #expect(viewModel.mat == nil)
        viewModel.endViewing()
    }

    @Test func movesTheZoomOnlyWhenZoomedAndLive() throws {
        let settings = try makeSettings()
        let viewModel = makeViewModel(settings: settings, link: FakeLink())
        settings.isDeskCameraZoomed = true

        #expect(!viewModel.canMoveZoom)
        viewModel.moveZoom(to: DeskCameraZoomArea(x: 0, y: 0))
        #expect(settings.deskCameraZoomArea == DeskCameraZoomArea())
    }

    @Test func reportsWhyTheCameraFailed() async throws {
        let link = FakeLink(error: .phoneNotAuthorised)
        let viewModel = makeViewModel(settings: try makeSettings(), link: link)

        viewModel.beginViewing()
        _ = try await link.waitForEvents(count: 2)
        try await Task.sleep(for: .milliseconds(50))
        #expect(viewModel.status == .failed(.phoneNotAuthorised))
        viewModel.endViewing()
    }

    @Test(arguments: [(DeskCameraError.phoneNotConnected, false), (.cameraInUse, true)])
    func tellsAMissingPhoneFromABusyOne(error: DeskCameraError, isAvailable: Bool) async throws {
        let link = FakeLink(error: error)
        let viewModel = makeViewModel(settings: try makeSettings(), link: link)
        #expect(!viewModel.isPhoneAvailable)

        viewModel.beginViewing()
        #expect(viewModel.isPhoneAvailable)
        for _ in 0..<200 where viewModel.status != .failed(error) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(viewModel.isPhoneAvailable == isAvailable)
        viewModel.endViewing()
    }

    @Test func rotatesBackToTheStart() throws {
        let settings = try makeSettings()
        let viewModel = makeViewModel(settings: settings, link: FakeLink())

        let turns = (0..<4).map { _ in
            viewModel.rotate()
            return settings.deskCameraQuarterTurns
        }
        #expect(turns == [1, 2, 3, 0])
    }
}
