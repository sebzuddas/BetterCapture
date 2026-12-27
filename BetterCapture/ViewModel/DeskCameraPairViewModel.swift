//
//  DeskCameraPairViewModel.swift
//  BetterCapture
//

import Foundation
import Observation
import OSLog

/// Records the screen and the desk together.
///
/// The two recordings know nothing of each other, so either can start, stop or fail alone.
/// This only starts and stops them together, and notes how they line up.
@MainActor
@Observable
final class DeskCameraPairViewModel {

    private let screen: RecorderViewModel
    let desk: DeskCameraViewModel
    @ObservationIgnored private var alignmentTask: Task<Void, Never>?

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BetterCapture",
        category: "DeskCameraPairViewModel"
    )

    var areBothRecording: Bool {
        screen.isRecording && desk.isRecording
    }

    /// Whether neither is recording, so both can be started
    var areBothIdle: Bool {
        screen.state == .idle && !desk.isRecording
    }

    /// Why both can't be started now, or `nil` if they can
    var unavailableReason: String? {
        if !screen.hasContentSelected {
            "Pick what to record on the screen first"
        } else if desk.settings.isDeskCameraMatOn {
            "Turn off Mat to record the desk"
        } else if !desk.canStartRecording {
            "The desk camera isn't ready"
        } else {
            nil
        }
    }

    init(screen: RecorderViewModel, desk: DeskCameraViewModel) {
        self.screen = screen
        self.desk = desk
        observeRecordings()
    }

    func startBoth() async {
        guard areBothIdle, unavailableReason == nil else { return }
        desk.startRecording()
        await screen.startRecording()
    }

    func stopBoth() async {
        async let screenStop: Void = screen.stopRecording()
        async let deskStop: Void = desk.stopRecording()
        _ = await (screenStop, deskStop)
    }

    // MARK: - Alignment

    /// Follows both recordings, however they were started
    private func observeRecordings() {
        let areBothRecording = withObservationTracking {
            self.areBothRecording
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeRecordings()
            }
        }

        // Pausing only the screen would shift it against the desk
        screen.allowsPause = !areBothRecording

        if areBothRecording, alignmentTask == nil {
            alignmentTask = Task { [weak self] in
                await self?.saveAlignment()
            }
        } else if !areBothRecording {
            alignmentTask?.cancel()
            alignmentTask = nil
        }
    }

    /// Waits until both files have begun, then saves the difference between them
    private func saveAlignment() async {
        while !Task.isCancelled {
            if !screen.isPaused, let screenStart = screen.fileStart, let deskStart = desk.fileStart {
                let info = DeskCameraPairInfo(
                    screenURL: screenStart.url, screenStart: screenStart.hostTime,
                    deskURL: deskStart.url, deskStart: deskStart.hostTime,
                    timelapseSpeed: desk.recordingTimelapseSpeed
                )
                do {
                    try info.write(besideDeskClip: deskStart.url)
                } catch {
                    logger.error("Failed to save how the recordings line up: \(error.localizedDescription)")
                }
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
