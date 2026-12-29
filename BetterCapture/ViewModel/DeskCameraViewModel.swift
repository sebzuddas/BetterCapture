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
    /// Whether the phone's light is on while its camera is. Not remembered, so it never comes as a surprise
    private(set) var isTorchOn = false
    /// Whether the running recording lacks the sound it should have
    private(set) var isMissingSound = false
    /// Recorded time so far
    private(set) var recordingDuration = Duration.zero
    /// The length of the finished timelapse so far
    private(set) var timelapseDuration = Duration.zero
    /// The frame around the mat, while Mat mode is on
    private(set) var mat: DeskCameraMatView?
    private(set) var photoStatus = DeskCameraPhotoStatus.none

    /// Whether the chosen kind of recording has sound
    var recordsSound: Bool {
        settings.captureMicrophone && settings.deskCameraMode == .video
    }

    /// The speed of the running recording, if it is a timelapse
    var recordingTimelapseSpeed: DeskCameraTimelapseSpeed? {
        recorder.withLock { $0?.timelapseSpeed }
    }

    /// The current recording's file and the host time at which it begins, once it has
    var fileStart: (url: URL, hostTime: Double)? {
        recorder.withLock { recorder in
            recorder.flatMap { recorder in recorder.fileStartTime.map { (recorder.url, $0) } }
        }
    }

    var canStartRecording: Bool {
        status == .live && !isRecording
    }

    var canTakePhoto: Bool {
        status == .live && mat != nil && photoStatus != .taking
    }

    /// Whether a phone seems to be there, even if its camera can't be used right now
    var isPhoneAvailable: Bool {
        switch status {
        case .off, .failed(.phoneNotConnected), .failed(.adbMissing), .failed(.scrcpyMissing): false
        case .connecting, .live, .failed: true
        }
    }

    /// What starting a recording does
    var recordTitle: String {
        settings.deskCameraMode == .timelapse ? "Record Desk Timelapse" : "Record Desk"
    }

    var formattedRecordingDuration: String {
        Self.formatted(recordingDuration)
    }

    var formattedTimelapseDuration: String {
        Self.formatted(timelapseDuration)
    }

    private static func formatted(_ duration: Duration) -> String {
        // Rounded down, as is usual for a running time
        let duration = Duration.seconds(duration.components.seconds)
        return duration.formatted(
            duration < .seconds(3600)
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
    /// Stands between the phone and the recorder in Mat mode
    @ObservationIgnored private nonisolated let transcoder = Mutex<DeskCameraMatTranscoder?>(nil)
    @ObservationIgnored private var recordingTask: Task<Void, Never>?
    /// Keeps the Mac awake while recording
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var viewerCount = 0
    @ObservationIgnored private var streamTask: Task<Void, Never>?
    @ObservationIgnored private var streamingOptions: DeskCameraOptions?
    @ObservationIgnored private var matTracker: DeskCameraMatTracker?
    /// Takes photos while Mat mode is streaming
    @ObservationIgnored private var photographer: DeskCameraPhotographer?

    /// How long to wait before looking for the phone again after a failure
    private static let retryInterval = Duration.seconds(2)
    /// For the whole 4K picture, which is only looked at and cut on the Mac
    private static let wholePictureEncoding = DeskCameraEncoding(codec: .hevc, bitRate: 20_000_000)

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
        observeEncoding()
    }

    // MARK: - Choices

    func select(_ lens: DeskCameraLens) {
        guard !isRecording else { return }
        settings.deskCameraLens = lens
        if lens != .main { settings.isDeskCameraMatOn = false }
        updateStream()
    }

    func setZoomed(_ isZoomed: Bool) {
        guard !isRecording else { return }
        settings.isDeskCameraZoomed = isZoomed
        if isZoomed { settings.isDeskCameraMatOn = false }
        updateStream()
    }

    /// Only the main camera can film in 4K, which leaves enough detail for cutting out the mat
    var canUseMat: Bool {
        settings.deskCameraLens == .main && !isRecording
    }

    func setMatOn(_ isOn: Bool) {
        guard canUseMat else { return }
        settings.isDeskCameraMatOn = isOn
        if isOn { settings.isDeskCameraZoomed = false }
        updateStream()
    }

    /// Whether dragging the picture moves the zoom
    var canMoveZoom: Bool {
        settings.isDeskCameraZoomed && status == .live && !isRecording
    }

    func moveZoom(to area: DeskCameraZoomArea) {
        guard canMoveZoom else { return }
        settings.deskCameraZoomArea = area
        updateStream()
    }

    func setTorchOn(_ isOn: Bool) {
        guard !isRecording else { return }
        isTorchOn = isOn
        updateStream()
    }

    func rotate() {
        guard !isRecording else { return }
        settings.deskCameraQuarterTurns += 1
        if matTracker != nil { startTrackingMat() }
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
            // Mat mode turns the picture itself
            quarterTurns: mat == nil ? settings.deskCameraQuarterTurns : 0,
            recordsSound: recordsSound,
            videoDelay: settings.deskCameraVideoDelay,
            timelapseSpeed: settings.deskCameraMode == .timelapse ? settings.deskCameraTimelapseSpeed : nil
        )
        let newTranscoder = mat.map { mat in
            DeskCameraMatTranscoder(
                frame: mat.frame.rect, quarterTurns: settings.deskCameraQuarterTurns,
                encoding: settings.deskCameraMatEncoding,
                // A timelapse is made of key frames, so it needs them all
                keyFrameInterval: settings.deskCameraMode == .timelapse ? 1 : 2
            ) { frame, clockOffset in
                newRecorder.append(frame, clockOffset: clockOffset)
            }
        }
        transcoder.withLock { $0 = newTranscoder }
        recorder.withLock { $0 = newRecorder }
        isRecording = true
        isMissingSound = false
        recordingDuration = .zero
        timelapseDuration = .zero
        // The display may still turn off
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled], reason: "Recording the desk")
        if recordsSound {
            Task { await startMicrophone(for: newRecorder) }
        }

        recordingTask = Task { [weak self] in
            for await event in newRecorder.events {
                switch event {
                case .started(let hasSound):
                    self?.startTimer()
                    if self?.recordsSound == true, !hasSound {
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
        let stoppedTranscoder = transcoder.withLock { transcoder in
            defer { transcoder = nil }
            return transcoder
        }

        timerTask?.cancel()
        await stopMicrophone()
        await stoppedTranscoder?.finish()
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

        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
        activity = nil
        isRecording = false
        updateStream()
    }

    // MARK: - Photos

    var dataset: DeskCameraDataset {
        DeskCameraDataset(folder: settings.outputDirectory.appending(path: "BetterCapture_Dataset"))
    }

    /// Saves the frame around the mat, once nothing moves in it
    func takePhoto() async {
        guard canTakePhoto, let photographer, let mat else { return }
        photoStatus = .taking
        _ = settings.startAccessingOutputDirectory()
        defer { settings.stopAccessingOutputDirectory() }

        do {
            // People may well be working beside the mat
            let area = mat.outline.map(CGRect.init(around:)) ?? mat.frame.rect
            let still = try await photographer.takeStill(watching: area)
            guard let frame = self.mat?.frame.rect else { throw DeskCameraPhotoError.streamEnded }
            let photo = try await DeskCameraPhoto.measured(
                still, frame: frame, quarterTurns: settings.deskCameraQuarterTurns,
                layout: settings.deskCameraMatLayout)
            settings.deskCameraMatLayout = photo.layout
            let dataset = dataset
            let record = try await dataset.save(photo)
            photoStatus = .saved(dataset.photoURL(id: record.id), measuredWith: record.measuredWith)
            logger.info("Desk photo saved: \(record.id), measured with \(record.measuredWith.rawValue)")
        } catch {
            logger.error("Desk photo failed: \(error.localizedDescription)")
            photoStatus = .failed(error as? DeskCameraPhotoError ?? .writingFailed)
        }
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
        let isMono = settings.isMicrophoneMono
        let microphone = MicrophoneLevelSource { sound, hostTime in
            recorder.append(isMono ? sound.mixedToMono() : sound, at: hostTime)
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
                self?.timelapseDuration = self?.recorder.withLock { $0?.fileDuration } ?? .zero
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    // MARK: - Streaming

    /// Follows the codec and quality settings, which can change while the picture is showing
    private func observeEncoding() {
        withObservationTracking {
            _ = settings.deskCameraEncoding
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeEncoding()
                self?.updateStream()
            }
        }
    }

    private func startTrackingMat() {
        let tracker = DeskCameraMatTracker(
            quarterTurns: settings.deskCameraQuarterTurns, layout: settings.deskCameraMatLayout)
        matTracker = tracker
        mat = tracker.view
    }

    private func followMat(_ result: DeskCameraMarkerFinder.Result) {
        matTracker?.update(with: result.markers, buffer: settings.deskCameraMatBuffer, at: result.time)
        // Leaves the views alone while nothing moves
        if mat != matTracker?.view { mat = matTracker?.view }
        if let mat { transcoder.withLock { $0 }?.follow(mat.frame.rect) }
    }

    /// Starts, stops or switches the stream to match what is needed now
    private func updateStream() {
        // Restarting the camera would end the recording. This runs again once it has stopped
        guard !isRecording else { return }

        let options = viewerCount > 0 ? DeskCameraOptions(
            lens: settings.deskCameraLens,
            zoomArea: settings.isDeskCameraZoomed ? settings.deskCameraZoomArea : nil,
            isWholePicture: settings.isDeskCameraMatOn,
            isTorchOn: isTorchOn,
            encoding: settings.isDeskCameraMatOn ? Self.wholePictureEncoding : settings.deskCameraEncoding
        ) : nil
        guard options != streamingOptions else { return }
        streamingOptions = options

        let previous = streamTask
        previous?.cancel()
        status = options == nil ? .off : .connecting

        streamTask = Task { [weak self] in
            // Only one stream can use the phone's cameras, so the previous one has to be gone
            await previous?.value
            guard let options else { return }

            while !Task.isCancelled, let self {
                await self.stream(options)
                try? await Task.sleep(for: Self.retryInterval)
            }
        }
    }

    private func stream(_ options: DeskCameraOptions) async {
        clock.withLock { $0 = DeskCameraClock() }
        let (firstFrame, signal) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingOldest(1))
        let liveTask = Task { [weak self] in
            for await _ in firstFrame {
                self?.status = .live
                return
            }
        }
        defer { liveTask.cancel() }

        let markerFinder = options.isWholePicture ? DeskCameraMarkerFinder() : nil
        let photographer = options.isWholePicture ? DeskCameraPhotographer() : nil
        self.photographer = photographer
        if let markerFinder {
            startTrackingMat()
            Task { [weak self] in
                for await result in markerFinder.results {
                    self?.followMat(result)
                }
            }
        }
        defer {
            markerFinder?.finish()
            photographer?.finish()
            self.photographer = nil
            matTracker = nil
            mat = nil
        }

        do {
            try await link.stream(options) { [preview, weak self] frame in
                preview.show(frame)
                markerFinder?.add(frame)
                photographer?.add(frame)
                signal.yield()
                guard let self else { return }
                let clockOffset = self.clock.withLock { clock in
                    clock.add(phoneTime: frame.phoneTime.seconds, arrivalTime: frame.arrivalTime.seconds)
                    return clock.offset ?? 0
                }
                if let transcoder = self.transcoder.withLock({ $0 }) {
                    transcoder.add(frame, clockOffset: clockOffset)
                } else {
                    self.recorder.withLock { $0 }?.append(frame, clockOffset: clockOffset)
                }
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
