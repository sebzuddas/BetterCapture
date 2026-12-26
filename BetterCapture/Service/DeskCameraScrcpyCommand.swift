//
//  DeskCameraScrcpyCommand.swift
//  BetterCapture
//

import Foundation

/// The command that starts scrcpy's server on the phone
nonisolated struct DeskCameraScrcpyCommand {

    static let serverPathOnPhone = "/data/local/tmp/bettercapture-scrcpy-server.jar"

    let version: String
    /// Tells connections apart, as 6 hex digits
    let connectionID: String
    let options: DeskCameraOptions

    /// The arguments for `adb shell`
    var shellArguments: [String] {
        ["CLASSPATH=\(Self.serverPathOnPhone)"] + serverCommand
    }

    /// The server's command line.
    ///
    /// Samsung's encoder setup crashes when this is too long: 253 characters works and 260
    /// doesn't. Options that match scrcpy's defaults are therefore left out, and `0` stands for `false`.
    var serverCommand: [String] {
        [
            "app_process", "/", "com.genymobile.scrcpy.Server", version,
            "scid=\(connectionID)",
            "tunnel_forward=true",
            "audio=0",
            "control=0",
            "video_source=camera",
            "camera_id=\(options.lens.cameraID)",
            "camera_size=1920x1080",
            "video_bit_rate=16000000",
            // Half of the wanted second, because scrcpy tells the encoder to expect
            // twice the frame rate the camera delivers
            "video_codec_options=i-frame-interval:float=.5"
        ] + (options.isZoomed ? ["camera_zoom=2"] : []) + (options.isTorchOn ? ["camera_torch=true"] : [])
    }

    static func makeConnectionID() -> String {
        let hex = String(UInt32.random(in: 1...0xFF_FFFF), radix: 16)
        return String(repeating: "0", count: 6 - hex.count) + hex
    }
}
