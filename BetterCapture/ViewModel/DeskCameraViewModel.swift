//
//  DeskCameraViewModel.swift
//  BetterCapture
//

import AVFoundation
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
    /// Whether the running recording lacks the sound it should have
    private(set) var isMissingSound = false
    /// Recorded time so far
    private(set) var recordingDuration = Duration.zero

    /// The current recording's file and the host time at which it begins, once it has
    var fileStart: (url: URL, hostTime: Double)? {
        recorder.withLock { recorder in
            recorder.flatMap { recorder in recorder.fileStartTime.map { (recorder.url, $0) } }
        }
    }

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
    @ObservationIgnored private let audioLevelMonitor: AudioLevelMonitor
    @ObservationIgnored private let permissionService: PermissionService
    @ObservationIgnored private let link: any DeskCameraLink
    @ObservationIgnored private var microphone: MicrophoneLevelSource?
    @ObservationIgnored private var microphoneObserver: (any NSObjectProtocol)?
    @ObservationIgnored private nonisolated let clock = Mutex(DeskCameraClock())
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
        audioLevelMonitor: AudioLevelMonitor,
        permissionService: PermissionService,
        link: any DeskCameraLink = DeskCameraScrcpyLink()
    ) {
        self.settings = settings
        self.notificationService = notificationService
        self.audioLevelMonitor = audioLevelMonitor
        self.permissionService = permissionService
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
            quarterTurns: settings.deskCameraQuarterTurns,
            recordsSound: settings.captureMicrophone,
            videoDelay: settings.deskCameraVideoDelay
        )
        recorder.withLock { $0 = newRecorder }
        isRecording = true
        isMissingSound = false
        recordingDuration = .zero
        if settings.captureMicrophone {
            Task { await startMicrophone(for: newRecorder) }
        }

        recordingTask = Task { [weak self] in
            for await event in newRecorder.events {
                switch event {
                case .started(let hasSound):
                    self?.startTimer()
                    if self?.settings.captureMicrophone == true, !hasSound {
                        self?.microphoneWasLost()
                    }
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
        await stopMicrophone()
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

    // MARK: - Microphone

    private func startMicrophone(for recorder: DeskCameraRecorder) async {
        await permissionService.requestMicrophonePermission()
        await audioLevelMonitor.deskRecordingWillStart()
        // The recording may have been stopped in the meantime
        guard self.recorder.withLock({ $0 }) === recorder else {
            audioLevelMonitor.deskRecordingDidStop()
            return
        }

        let meter = audioLevelMonitor.meter
        let microphone = MicrophoneLevelSource { sound, hostTime in
            recorder.append(sound, at: hostTime)
            // A screen recording already feeds the meter with the same microphone
            if !meter.isFedByScreenRecording.load(ordering: .relaxed) {
                meter.ingest(sound, from: .microphone)
            }
        }
        self.microphone = microphone

        let deviceID = settings.selectedMicrophoneID ?? AVCaptureDevice.default(for: .audio)?.uniqueID
        microphoneObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard (notification.object as? AVCaptureDevice)?.uniqueID == deviceID else { return }
            MainActor.assumeIsolated { self?.microphoneWasLost() }
        }
        await microphone.start(deviceID: deviceID)
    }

    private func stopMicrophone() async {
        if let microphoneObserver {
            NotificationCenter.default.removeObserver(microphoneObserver)
            self.microphoneObserver = nil
        }
        await microphone?.stop()
        microphone = nil
        audioLevelMonitor.deskRecordingDidStop()
    }

    private func microphoneWasLost() {
        guard isRecording, !isMissingSound else { return }
        isMissingSound = true
        notificationService.sendMicrophoneLostNotification()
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
        clock.withLock { $0 = DeskCameraClock() }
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
                signal.yield()
                guard let self else { return }
                let clockOffset = self.clock.withLock { clock in
                    clock.add(phoneTime: frame.phoneTime.seconds, arrivalTime: frame.arrivalTime.seconds)
                    return clock.offset ?? 0
                }
                self.recorder.withLock { $0 }?.append(frame, clockOffset: clockOffset)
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
