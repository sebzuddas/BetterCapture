//
//  DeskCameraViewModel.swift
//  BetterCapture
//

import Foundation
import Observation
import OSLog

/// The state and actions of the desk camera, separate from screen recording
@MainActor
@Observable
final class DeskCameraViewModel {

    enum Status: Equatable {
        case off
        case connecting
        case live
        case failed(DeskCameraError)
    }

    // MARK: - Properties

    private(set) var status = Status.off

    let settings: SettingsStore
    /// Shows the phone's picture in the menu
    let preview = DeskCameraPreview()

    @ObservationIgnored private let link: any DeskCameraLink
    @ObservationIgnored private var viewerCount = 0
    @ObservationIgnored private var streamTask: Task<Void, Never>?
    @ObservationIgnored private var streamingLens: DeskCameraLens?

    /// How long to wait before looking for the phone again after a failure
    private static let retryInterval = Duration.seconds(2)

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BetterCapture",
        category: "DeskCameraViewModel"
    )

    // MARK: - Initialization

    init(settings: SettingsStore, link: any DeskCameraLink = DeskCameraScrcpyLink()) {
        self.settings = settings
        self.link = link
    }

    // MARK: - Choices

    func select(_ lens: DeskCameraLens) {
        settings.deskCameraLens = lens
        updateStream()
    }

    func rotate() {
        settings.deskCameraQuarterTurns += 1
    }

    // MARK: - Visibility

    /// Call when a view showing the camera appears
    func beginViewing() {
        viewerCount += 1
        updateStream()
    }

    /// Call when a view showing the camera disappears
    func endViewing() {
        guard viewerCount > 0 else { return }
        viewerCount -= 1
        updateStream()
    }

    // MARK: - Streaming

    /// Starts, stops or switches the stream to match what is needed now
    private func updateStream() {
        let lens = viewerCount > 0 ? settings.deskCameraLens : nil
        guard lens != streamingLens else { return }
        streamingLens = lens

        let previous = streamTask
        previous?.cancel()
        status = lens == nil ? .off : .connecting

        streamTask = Task { [weak self] in
            // Only one stream can use the phone's cameras, so the previous one has to be gone
            await previous?.value
            guard let lens else { return }

            while !Task.isCancelled, let self {
                await self.stream(lens)
                try? await Task.sleep(for: Self.retryInterval)
            }
        }
    }

    private func stream(_ lens: DeskCameraLens) async {
        let (firstFrame, signal) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingOldest(1))
        let liveTask = Task { [weak self] in
            for await _ in firstFrame {
                self?.status = .live
                return
            }
        }
        defer { liveTask.cancel() }

        do {
            try await link.stream(lens) { [preview] frame in
                preview.show(frame)
                signal.yield()
            }
        } catch {
            guard !Task.isCancelled else { return }
            logger.error("Desk camera failed: \(error.localizedDescription)")
            status = .failed(error as? DeskCameraError ?? .streamEnded)
        }
    }
}
