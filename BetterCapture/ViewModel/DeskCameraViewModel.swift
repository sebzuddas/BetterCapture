//
//  DeskCameraViewModel.swift
//  BetterCapture
//

import Foundation
import Observation
import OSLog
import Synchronization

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
    private(set) var isRecording = false
    /// Recorded time so far
    private(set) var recordingDuration = Duration.zero

    var canStartRecording: Bool {
        status == .live && !isRecording
    }

    var formattedRecordingDuration: String {
        recordingDuration.formatted(
            recordingDuration < .seconds(3600)
                ? .time(pattern: .minuteSecond(padMinuteToLength: 2))
                : .time(pattern: .hourMinuteSecond)
        )
    }

    let settings: SettingsStore
    /// Shows the phone's picture in the menu
    let preview = DeskCameraPreview()

    @ObservationIgnored private let notificationService: NotificationService
    @ObservationIgnored private let link: any DeskCameraLink
    /// Receives the frames as well while recording
    @ObservationIgnored private nonisolated let recorder = Mutex<DeskCameraRecorder?>(nil)
    @ObservationIgnored private var recordingTask: Task<Void, Never>?
    @ObservationIgnored private var timerTask: Task<Void, Never>?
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

    init(
        settings: SettingsStore,
        notificationService: NotificationService,
        link: any DeskCameraLink = DeskCameraScrcpyLink()
    ) {
        self.settings = settings
        self.notificationService = notificationService
        self.link = link
    }

    // MARK: - Choices

    func select(_ lens: DeskCameraLens) {
        guard !isRecording else { return }
        settings.deskCameraLens = lens
        updateStream()
    }

    func rotate() {
        guard !isRecording else { return }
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

    // MARK: - Recording

    func startRecording() {
        guard canStartRecording else { return }

        _ = settings.startAccessingOutputDirectory()
        let newRecorder = DeskCameraRecorder(
            url: settings.generateDeskCameraOutputURL(),
            quarterTurns: settings.deskCameraQuarterTurns
        )
        recorder.withLock { $0 = newRecorder }
        isRecording = true
        recordingDuration = .zero

        recordingTask = Task { [weak self] in
            for await event in newRecorder.events {
                switch event {
                case .started:
                    self?.startTimer()
                case .failed:
                    await self?.stopRecording(because: .writingFailed)
                }
            }
        }
        logger.info("Desk recording started: \(newRecorder.url.lastPathComponent)")
    }

    /// Stops recording and saves the file, however much was recorded
    /// - Parameter error: What ended the recording, if it wasn't the user
    func stopRecording(because error: DeskCameraError? = nil) async {
        let stopped = recorder.withLock { recorder in
            defer { recorder = nil }
            return recorder
        }
        guard let stopped else { return }

        timerTask?.cancel()
        let isComplete = await stopped.finish()
        let url = stopped.url
        let fileExists = FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
        settings.stopAccessingOutputDirectory()

        if isComplete, error == nil {
            notificationService.sendRecordingSavedNotification(fileURL: url)
        } else {
            notificationService.sendRecordingFailedNotification(
                error: error ?? .streamEnded, partialFileURL: fileExists ? url : nil)
        }
        logger.info("Desk recording ended: \(url.lastPathComponent), complete: \(isComplete)")

        isRecording = false
        updateStream()
    }

    private func startTimer() {
        let start = ContinuousClock.now
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.recordingDuration = start.duration(to: .now)
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    // MARK: - Streaming

    /// Starts, stops or switches the stream to match what is needed now
    private func updateStream() {
        let lens = viewerCount > 0 || isRecording ? settings.deskCameraLens : nil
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
            try await link.stream(lens) { [preview, weak self] frame in
                preview.show(frame)
                self?.recorder.withLock { $0 }?.append(frame)
                signal.yield()
            }
        } catch {
            guard !Task.isCancelled else { return }
            logger.error("Desk camera failed: \(error.localizedDescription)")
            let error = error as? DeskCameraError ?? .streamEnded
            status = .failed(error)
            await stopRecording(because: error)
        }
    }
}
