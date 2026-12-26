//
//  DeskCameraServerProcess.swift
//  BetterCapture
//

import Foundation
import Synchronization

/// scrcpy's server running on the phone, held open by an `adb shell` on the Mac.
///
/// `Process` isn't `Sendable`, but it is only started in `init` and then asked for its
/// state or stopped, which it allows from any thread.
nonisolated final class DeskCameraServerProcess: @unchecked Sendable {

    /// How long the server gets to release the camera after its connection has closed
    private static let exitTimeout = Duration.seconds(2)

    private let process = Process()
    private let output = Mutex("")

    /// What the server printed so far
    var log: String { output.withLock { $0 } }

    var isRunning: Bool { process.isRunning }

    var reportsCameraInUse: Bool { Self.reportsCameraInUse(log) }

    init(arguments: [String]) throws {
        let pipe = Pipe()
        process.executableURL = DeskCameraTools.adb
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = pipe
        // Without this, adb would read the app's own input
        process.standardInput = FileHandle.nullDevice

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            self?.output.withLock { $0 += String(decoding: data, as: UTF8.self) }
        }
        try process.run()
    }

    /// Waits for the server to exit by itself, which it does once its connection has closed
    func stop() async {
        let deadline = ContinuousClock.now + Self.exitTimeout
        while process.isRunning, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        if process.isRunning {
            process.terminate()
        }
    }

    static func reportsCameraInUse(_ log: String) -> Bool {
        ["CAMERA_IN_USE", "MAX_CAMERAS_IN_USE", "already in use", "higher-priority"]
            .contains { log.localizedStandardContains($0) }
    }
}
