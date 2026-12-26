//
//  AudioLevelMonitor.swift
//  BetterCapture
//

import AVFoundation
import Observation
import Synchronization

/// Provides the live levels shown by the sound indicators.
///
/// While recording, the capture engine feeds ``meter`` with the audio it records. While idle,
/// the monitor captures the enabled sources itself, but only while a view showing the
/// indicators is visible: such views call ``beginMonitoring()`` and ``endMonitoring()``.
@MainActor
@Observable
final class AudioLevelMonitor {

    // MARK: - Properties

    private(set) var systemAudio = AudioSpectrum.none
    private(set) var microphone = AudioSpectrum.none
    private(set) var microphoneMeter = MicrophoneMeter()

    /// Receives the sample buffers of recordings and of the idle sources
    let meter = AudioLevelMeter()

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let systemAudioSource: SystemAudioLevelSource
    @ObservationIgnored private let microphoneSource: MicrophoneLevelSource

    /// The microphone ``microphoneMeter`` belongs to
    @ObservationIgnored private var meteredMicrophoneID: String?
    @ObservationIgnored private var viewerCount = 0
    @ObservationIgnored private var isRecording = false
    @ObservationIgnored private var isDeskRecording = false
    @ObservationIgnored private var updateTask: Task<Void, Never>?
    @ObservationIgnored private var sampleTask: Task<Void, Never>?

    /// What the idle sources are currently set up for, to restart them only on a change
    @ObservationIgnored private var runningSources = IdleSources.none

    /// How often the indicators are updated
    private static let sampleInterval = Duration.milliseconds(30)

    /// How much of the spectrum is kept per update while a source sends no audio
    private static let idleDecay: Float = 0.85

    // MARK: - Initialization

    init(settings: SettingsStore) {
        self.settings = settings
        self.systemAudioSource = SystemAudioLevelSource(meter: meter)
        self.microphoneSource = MicrophoneLevelSource(meter: meter)
        observeSettings()
    }

    // MARK: - Visibility

    /// Call when a view showing the indicators appears
    func beginMonitoring() {
        viewerCount += 1
        guard viewerCount == 1 else { return }
        startSampling()
        updateSources()
    }

    /// Call when a view showing the indicators disappears
    func endMonitoring() {
        guard viewerCount > 0 else { return }
        viewerCount -= 1
        guard viewerCount == 0 else { return }
        stopSampling()
        updateSources()
    }

    /// Call after microphone access was granted, since a source started without it stays silent
    func microphoneAccessWasGranted() {
        runningSources.microphone = false
        updateSources()
    }

    func clearClipping() {
        microphoneMeter.clearClipping()
    }

    // MARK: - Recording

    /// Stops the idle sources, so they are released before the recording opens the devices
    func recordingWillStart() async {
        isRecording = true
        meter.isFedByScreenRecording.store(settings.captureMicrophone, ordering: .relaxed)
        updateSources()
        await updateTask?.value
    }

    /// Resumes the idle sources if a view is still showing the indicators
    func recordingDidStop() {
        isRecording = false
        meter.isFedByScreenRecording.store(false, ordering: .relaxed)
        updateSources()
    }

    /// Releases the microphone, because a desk recording feeds ``meter`` with the sound it records
    func deskRecordingWillStart() async {
        isDeskRecording = true
        updateSources()
        await updateTask?.value
    }

    func deskRecordingDidStop() {
        isDeskRecording = false
        updateSources()
    }

    // MARK: - Sampling

    private func startSampling() {
        sampleTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.sampleInterval)
                self?.sample()
            }
        }
    }

    private func stopSampling() {
        sampleTask?.cancel()
        sampleTask = nil
        _ = meter.drain()
        _ = meter.readMicrophoneLevel()
        systemAudio = .none
        microphone = .none
        microphoneMeter = MicrophoneMeter()
    }

    /// Shows the latest spectra, fading a source out once its audio stops arriving
    private func sample() {
        let latest = meter.drain()
        systemAudio = latest.systemAudio ?? systemAudio.decayed(by: Self.idleDecay)
        microphone = latest.microphone ?? microphone.decayed(by: Self.idleDecay)

        guard settings.captureMicrophone else { return }
        let deviceID = settings.selectedMicrophoneID ?? AVCaptureDevice.default(for: .audio)?.uniqueID
        if deviceID != meteredMicrophoneID {
            meteredMicrophoneID = deviceID
            microphoneMeter = MicrophoneMeter()
        }
        microphoneMeter.update(
            with: meter.readMicrophoneLevel(),
            at: .now,
            silenceThreshold: deviceID.map(settings.silenceThreshold) ?? MicrophoneMeter.defaultSilenceThreshold
        )
    }

    // MARK: - Idle Sources

    /// Which idle sources should run, and on which microphone
    private struct IdleSources: Equatable {
        var systemAudio = false
        var microphone = false
        var microphoneID: String?

        static let none = IdleSources()
    }

    private var desiredSources: IdleSources {
        guard viewerCount > 0, !isRecording else { return .none }
        let microphone = settings.captureMicrophone && !isDeskRecording
        return IdleSources(
            systemAudio: settings.captureSystemAudio,
            microphone: microphone,
            microphoneID: microphone ? settings.selectedMicrophoneID : nil
        )
    }

    /// Restarts the idle sources whenever a setting they depend on changes
    private func observeSettings() {
        withObservationTracking {
            _ = (settings.captureSystemAudio, settings.captureMicrophone, settings.selectedMicrophoneID)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.updateSources()
                self?.observeSettings()
            }
        }
    }

    /// Brings the idle sources in line with ``desiredSources``.
    ///
    /// Updates run one after another, each reading the latest state when it starts,
    /// so quick changes can never leave a source running that should be stopped.
    private func updateSources() {
        let previous = updateTask
        updateTask = Task { [weak self] in
            await previous?.value
            await self?.applyDesiredSources()
        }
    }

    private func applyDesiredSources() async {
        let desired = desiredSources
        guard desired != runningSources else { return }

        if desired.systemAudio != runningSources.systemAudio {
            if desired.systemAudio {
                await systemAudioSource.start()
            } else {
                await systemAudioSource.stop()
            }
        }

        if desired.microphone != runningSources.microphone || desired.microphoneID != runningSources.microphoneID {
            if desired.microphone {
                await microphoneSource.start(deviceID: desired.microphoneID)
            } else {
                await microphoneSource.stop()
            }
        }

        runningSources = desired
    }
}
