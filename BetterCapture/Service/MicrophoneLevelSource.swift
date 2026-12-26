//
//  MicrophoneLevelSource.swift
//  BetterCapture
//

import AVFoundation
import OSLog
import Synchronization

/// Captures a microphone outside of a screen recording, to meter its level or for a desk recording.
///
/// `AVCaptureSession` blocks while starting and stopping, so the session is only touched on
/// its own serial queue, as Apple recommends. That queue is what makes this type `Sendable`.
nonisolated final class MicrophoneLevelSource: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate,
    @unchecked Sendable {

    /// Receives the sound and when it was captured, on the host clock
    private let onSound: @Sendable (CMSampleBuffer, CMTime) -> Void
    private let sessionQueue = DispatchQueue(label: "com.bettercapture.microphoneLevelSession")
    private let sampleQueue = DispatchQueue(label: "com.bettercapture.microphoneLevelSamples", qos: .utility)
    private var session: AVCaptureSession?
    /// The clock the session's timestamps are on, also needed on the sample queue
    private let sessionClock = Mutex<CMClock?>(nil)

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BetterCapture",
        category: "MicrophoneLevelSource"
    )

    init(onSound: @escaping @Sendable (CMSampleBuffer, CMTime) -> Void) {
        self.onSound = onSound
    }

    convenience init(meter: AudioLevelMeter) {
        self.init { sampleBuffer, _ in meter.ingest(sampleBuffer, from: .microphone) }
    }

    /// Starts metering the given device, replacing any running one.
    /// - Parameter deviceID: The device's unique ID, or `nil` for the system default.
    func start(deviceID: String?) async {
        await perform {
            self.stopSession()

            // Never prompt from here: the permission is requested where recording is set up
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }

            let device = deviceID.flatMap(AVCaptureDevice.init(uniqueID:)) ?? AVCaptureDevice.default(for: .audio)
            guard let device else {
                self.logger.error("No microphone available for metering")
                return
            }

            do {
                let session = AVCaptureSession()
                let input = try AVCaptureDeviceInput(device: device)
                let output = AVCaptureAudioDataOutput()
                output.setSampleBufferDelegate(self, queue: self.sampleQueue)

                guard session.canAddInput(input), session.canAddOutput(output) else { return }
                session.addInput(input)
                session.addOutput(output)
                session.startRunning()
                self.sessionClock.withLock { $0 = session.synchronizationClock }

                self.session = session
                self.logger.info("Metering microphone \(device.localizedName)")
            } catch {
                self.logger.error("Failed to meter microphone: \(error.localizedDescription)")
            }
        }
    }

    /// Stops metering, if it is running
    func stop() async {
        await perform {
            self.stopSession()
        }
    }

    // MARK: - AVCaptureAudioDataOutputSampleBufferDelegate

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let time = sampleBuffer.presentationTimeStamp
        let clock = sessionClock.withLock { $0 }
        onSound(sampleBuffer, clock?.convertTime(time, to: CMClock.hostTimeClock) ?? time)
    }

    // MARK: - Private

    /// Runs the work on the session queue and waits for it
    private func perform(_ work: @escaping @Sendable () -> Void) async {
        await withCheckedContinuation { continuation in
            sessionQueue.async {
                work()
                continuation.resume()
            }
        }
    }

    /// Must run on the session queue
    private func stopSession() {
        guard let session else { return }
        session.stopRunning()
        self.session = nil
    }
}
