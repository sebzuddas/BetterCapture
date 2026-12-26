//
//  DeskCameraScrcpyCommand.swift
//  BetterCapture
//

import Foundation

/// The command that starts scrcpy's server on the phone
nonisolated struct DeskCameraScrcpyCommand {

    static let serverPathOnPhone = "/data/local/tmp/bettercapture-scrcpy-server.jar"
    /// The socket's name when the command has no `scid`, which would make it too long.
    /// scrcpy's own windows always have one.
    static let socketName = "scrcpy"
    /// Finds this app's server on the phone, but not scrcpy's own, which spells out `false`.
    /// The brackets keep the pattern from finding the shell that runs it.
    static let processPattern = "'[s]crcpy.Server .* audio=0'"

    let version: String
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
            "tunnel_forward=true",
            "audio=0",
            "control=0",
            "video_source=camera",
            "camera_id=\(options.lens.cameraID)",
            "camera_size=\(cameraSize)",
            "video_bit_rate=16000000",
            // Half of the wanted second, because scrcpy tells the encoder to expect
            // twice the frame rate the camera delivers
            "video_codec_options=i-frame-interval:float=.5"
        ] + crop + (options.isTorchOn ? ["camera_torch=true"] : [])
    }

    private var cameraSize: String {
        guard options.zoomArea != nil else { return "1920x1080" }
        let size = options.lens.zoomSourceSize
        return "\(size.width)x\(size.height)"
    }

    /// Zooms by cutting an area out of a larger picture, because `camera_zoom` only zooms in to the centre
    private var crop: [String] {
        guard let area = options.zoomArea else { return [] }
        let size = options.lens.zoomSourceSize
        let (width, height) = (size.width / 2, size.height / 2)
        // Video needs even positions
        let x = Int(area.x * Double(width) / 2) * 2
        let y = Int(area.y * Double(height) / 2) * 2
        return ["crop=\(width):\(height):\(x):\(y)"]
    }
}
