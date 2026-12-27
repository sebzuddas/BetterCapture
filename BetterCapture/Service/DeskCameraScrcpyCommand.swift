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

    /// Stands in for `app_process` to keep the command short
    private static let processName = "s"

    let version: String
    let options: DeskCameraOptions

    /// The arguments for `adb shell`
    var shellArguments: [String] {
        ["CLASSPATH=\(Self.serverPathOnPhone)", "exec", "-a", Self.processName, "app_process"]
            + serverCommand.dropFirst()
    }

    /// The server's command line, as the phone sees it.
    ///
    /// Samsung's encoder setup crashes when this is too long: 253 characters works and 255
    /// doesn't. Options that match scrcpy's defaults are therefore left out, and `0` stands for `false`.
    var serverCommand: [String] {
        [
            Self.processName, "/", "com.genymobile.scrcpy.Server", version,
            "tunnel_forward=true",
            "audio=0",
            "control=0",
            "video_source=camera",
            "camera_id=\(options.lens.cameraID)",
            "camera_size=\(cameraSize)",
            // Half of the wanted second, because scrcpy tells the encoder to expect
            // twice the frame rate the camera delivers.
            // The bitrate is shorter here than as `video_bit_rate`
            "video_codec_options=i-frame-interval:float=.5,bitrate=\(options.encoding.bitRate)"
        ] + (options.encoding.codec == .hevc ? ["video_codec=h265"] : []) + crop + (options.isTorchOn ? ["camera_torch=true"] : [])
    }

    private var cameraSize: String {
        guard options.zoomArea != nil || options.isWholePicture else { return "1920x1080" }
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
