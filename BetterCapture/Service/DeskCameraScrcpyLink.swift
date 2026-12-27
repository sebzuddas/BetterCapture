//
//  DeskCameraScrcpyLink.swift
//  BetterCapture
//

import CoreMedia
import Foundation
import Network
import OSLog
import Synchronization

/// Streams the phone's cameras through scrcpy's server, over USB
nonisolated struct DeskCameraScrcpyLink: DeskCameraLink {

    private static let port: NWEndpoint.Port = 27200
    /// scrcpy sends the phone's name before the video, padded to this size
    private static let deviceNameByteCount = 64
    /// Then come the codec's name and the picture's size, which the video itself holds as well
    private static let streamInfoByteCount = 4 + 12
    private static let connectTimeout = Duration.seconds(10)
    /// How long the phone may send nothing before the stream counts as lost
    private static let stallTimeout = Duration.seconds(5)

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BetterCapture",
        category: "DeskCameraScrcpyLink"
    )

    func stream(
        _ options: DeskCameraOptions,
        onFrame: @escaping @Sendable (DeskCameraFrame) -> Void
    ) async throws {
        let version = try await installedVersion()
        try await DeskCameraTools.startADBServer()
        let phone = try await DeskCameraTools.connectedPhone()
        let command = DeskCameraScrcpyCommand(
            version: version,
            options: options
        )

        let adb = DeskCameraTools.adb
        let pushed = try await DeskCameraTools.run(adb, [
            "-s", phone, "push",
            DeskCameraTools.scrcpyServer.path(percentEncoded: false), DeskCameraScrcpyCommand.serverPathOnPhone
        ])
        let forwarded = try await DeskCameraTools.run(adb, [
            "-s", phone, "forward", "tcp:\(Self.port)", "localabstract:\(DeskCameraScrcpyCommand.socketName)"
        ])
        guard pushed.succeeded, forwarded.succeeded else {
            logger.error("adb failed: \(pushed.output) \(forwarded.output)")
            throw DeskCameraError.phoneNotConnected
        }
        try Task.checkCancellation()

        let server = try DeskCameraServerProcess(arguments: ["-s", phone, "shell"] + command.shellArguments)

        var failure: (any Error)?
        do {
            try await receiveFrames(from: server, codec: options.encoding.codec, version: version, onFrame: onFrame)
        } catch {
            failure = error
        }

        // Cleaning up has to finish even when this task was cancelled, or the camera stays in use
        await Task {
            // Left alone, the server takes over a second to notice that nobody is listening
            _ = try? await DeskCameraTools.run(adb, [
                "-s", phone, "shell", "pkill", "-f", DeskCameraScrcpyCommand.processPattern
            ])
            await server.stop()
            _ = try? await DeskCameraTools.run(adb, ["-s", phone, "forward", "--remove", "tcp:\(Self.port)"])
        }.value

        try Task.checkCancellation()
        logger.error("Stream ended: \(failure?.localizedDescription ?? "no error"), server log: \(server.log)")
        if let failure = failure as? DeskCameraError, failure != .streamEnded {
            throw failure
        }
        if server.reportsCameraInUse {
            throw DeskCameraError.cameraInUse
        }
        // Tells an unplugged phone from one that just stopped sending
        _ = try await DeskCameraTools.connectedPhone()
        throw DeskCameraError.streamEnded
    }

    // MARK: - Setup

    private func installedVersion() async throws -> String {
        let fileManager = FileManager.default
        guard fileManager.isExecutableFile(atPath: DeskCameraTools.adb.path(percentEncoded: false)) else {
            throw DeskCameraError.adbMissing
        }
        guard fileManager.isExecutableFile(atPath: DeskCameraTools.scrcpy.path(percentEncoded: false)),
              fileManager.fileExists(atPath: DeskCameraTools.scrcpyServer.path(percentEncoded: false)),
              let version = DeskCameraTools.version(
                in: try await DeskCameraTools.run(DeskCameraTools.scrcpy, ["--version"]).output
              ) else {
            throw DeskCameraError.scrcpyMissing
        }
        return version
    }

    /// Connects to the server.
    ///
    /// adb accepts connections before the server is listening and then drops them, so this
    /// retries until the server's first byte arrives.
    private func connect(to server: DeskCameraServerProcess) async throws -> NWConnection {
        let deadline = ContinuousClock.now + Self.connectTimeout

        while ContinuousClock.now < deadline, server.isRunning {
            let connection = NWConnection(host: "127.0.0.1", port: Self.port, using: .tcp)
            connection.start(queue: .global(qos: .userInteractive))
            // A refused connection may wait forever for the network to change
            let timeout = Task {
                try await Task.sleep(until: deadline)
                connection.cancel()
            }
            defer { timeout.cancel() }

            let isReady = await withTaskCancellationHandler {
                (try? await connection.receive(byteCount: 1)) != nil
            } onCancel: {
                connection.cancel()
            }
            if isReady { return connection }

            connection.cancel()
            try await Task.sleep(for: .milliseconds(50))
        }
        throw DeskCameraError.streamEnded
    }

    // MARK: - Receiving

    private func receiveFrames(
        from server: DeskCameraServerProcess,
        codec: DeskCameraEncoding.Codec,
        version: String,
        onFrame: @Sendable (DeskCameraFrame) -> Void
    ) async throws {
        let connection = try await connect(to: server)
        let lastArrival = Mutex(ContinuousClock.now)

        try await withThrowingTaskGroup(of: Void.self) { group in
            // Cancelling the connection is what ends a receive that would otherwise wait forever
            group.addTask {
                defer { connection.cancel() }
                while lastArrival.withLock({ $0.duration(to: .now) }) < Self.stallTimeout {
                    try await Task.sleep(for: .milliseconds(500))
                }
            }
            defer { group.cancelAll() }

            _ = try await connection.receive(byteCount: Self.deviceNameByteCount + Self.streamInfoByteCount)
            var format: CMVideoFormatDescription?

            while true {
                let headerData = try await connection.receive(byteCount: DeskCameraPacketHeader.byteCount)
                guard let header = DeskCameraPacketHeader(headerData) else {
                    throw DeskCameraError.unexpectedData(scrcpyVersion: version)
                }
                let payload = try await connection.receive(byteCount: header.payloadSize)
                let arrivalTime = CMClock.hostTimeClock.time
                lastArrival.withLock { $0 = .now }

                switch header.kind {
                case .config:
                    format = DeskCameraH264.formatDescription(from: payload, codec: codec)
                case .frame(let isKeyFrame, let microseconds):
                    let data = DeskCameraH264.lengthPrefixed(payload)
                    guard let format, !data.isEmpty else {
                        throw DeskCameraError.unexpectedData(scrcpyVersion: version)
                    }
                    onFrame(DeskCameraFrame(
                        data: try DeskCameraH264.blockBuffer(with: data),
                        format: format,
                        isKeyFrame: isKeyFrame,
                        phoneTime: CMTime(value: microseconds, timescale: 1_000_000),
                        arrivalTime: arrivalTime
                    ))
                }
            }
        }
    }
}

private nonisolated extension NWConnection {

    /// Reads exactly this many bytes, failing if the connection closes first
    func receive(byteCount: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            receive(minimumIncompleteLength: byteCount, maximumLength: byteCount) { data, _, _, _ in
                if let data, data.count == byteCount {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: DeskCameraError.streamEnded)
                }
            }
        }
    }
}
