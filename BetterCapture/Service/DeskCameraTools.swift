//
//  DeskCameraTools.swift
//  BetterCapture
//

import Foundation

/// Runs the Homebrew tools that talk to the phone.
///
/// They are found by their full paths, since apps opened from Finder don't get the terminal's `PATH`.
nonisolated enum DeskCameraTools {

    static let adb = URL(filePath: "/opt/homebrew/bin/adb")
    static let scrcpy = URL(filePath: "/opt/homebrew/bin/scrcpy")
    static let scrcpyServer = URL(filePath: "/opt/homebrew/share/scrcpy/scrcpy-server")

    /// Runs a tool and returns what it printed, whether or not it succeeded
    @discardableResult
    static func run(_ tool: URL, _ arguments: [String]) async throws -> (succeeded: Bool, output: String) {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = pipe

        let succeeded = try await finish(process)
        let output = try pipe.fileHandleForReading.readToEnd() ?? Data()
        return (succeeded, String(decoding: output, as: UTF8.self))
    }

    /// Starts adb's background server if it isn't running.
    ///
    /// The server outlives the command and may keep its output open, so nothing is read from it.
    static func startADBServer() async throws {
        let process = Process()
        process.executableURL = adb
        process.arguments = ["start-server"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        _ = try await finish(process)
    }

    /// The serial number of the phone connected over USB
    static func connectedPhone() async throws -> String {
        try phone(inDeviceList: await run(adb, ["devices", "-l"]).output)
    }

    /// Finds the phone in the output of `adb devices -l`
    static func phone(inDeviceList list: String) throws -> String {
        let devices = list.split(separator: "\n").dropFirst()
            .map { $0.split(separator: " ", omittingEmptySubsequences: true) }
            .filter { $0.count > 1 && !$0[0].hasPrefix("emulator-") }

        if let phone = devices.first(where: { $0[1] == "device" }) {
            return String(phone[0])
        }
        throw devices.contains { $0[1] == "unauthorized" }
            ? DeskCameraError.phoneNotAuthorised
            : DeskCameraError.phoneNotConnected
    }

    /// The version in the output of `scrcpy --version`, such as `5.2`
    static func version(in output: String) -> String? {
        let words = output.split(whereSeparator: \.isWhitespace)
        guard words.count > 1, words[0] == "scrcpy" else { return nil }
        return String(words[1])
    }

    private static func finish(_ process: Process) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus == 0) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }
}
