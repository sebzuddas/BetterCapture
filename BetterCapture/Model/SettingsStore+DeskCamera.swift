//
//  SettingsStore+DeskCamera.swift
//  BetterCapture
//

import Foundation

extension SettingsStore {

    /// The phone camera that films the desk
    var deskCameraLens: DeskCameraLens {
        get {
            access(keyPath: \.deskCameraLens)
            return defaults.string(forKey: "deskCameraLens").flatMap(DeskCameraLens.init) ?? .main
        }
        set {
            withMutation(keyPath: \.deskCameraLens) {
                defaults.set(newValue.rawValue, forKey: "deskCameraLens")
            }
        }
    }

    /// Whether the desk camera zooms in to 2x
    var isDeskCameraZoomed: Bool {
        get {
            access(keyPath: \.isDeskCameraZoomed)
            return defaults.bool(forKey: "isDeskCameraZoomed")
        }
        set {
            withMutation(keyPath: \.isDeskCameraZoomed) {
                defaults.set(newValue, forKey: "isDeskCameraZoomed")
            }
        }
    }

    /// Whether the desk camera's frame follows the cutting mat
    var isDeskCameraMatOn: Bool {
        get {
            access(keyPath: \.isDeskCameraMatOn)
            return defaults.bool(forKey: "isDeskCameraMatOn")
        }
        set {
            withMutation(keyPath: \.isDeskCameraMatOn) {
                defaults.set(newValue, forKey: "isDeskCameraMatOn")
            }
        }
    }

    /// The gap that the frame leaves around the cutting mat, in millimetres
    var deskCameraMatBuffer: Double {
        get {
            access(keyPath: \.deskCameraMatBuffer)
            return defaults.object(forKey: "deskCameraMatBuffer") as? Double ?? 15
        }
        set {
            withMutation(keyPath: \.deskCameraMatBuffer) {
                defaults.set(newValue, forKey: "deskCameraMatBuffer")
            }
        }
    }

    /// Where the markers are on the cutting mat, as last measured by a photo
    var deskCameraMatLayout: DeskCameraMatLayout {
        get {
            access(keyPath: \.deskCameraMatLayout)
            return defaults.data(forKey: "deskCameraMatLayout")
                .flatMap { try? JSONDecoder().decode(DeskCameraMatLayout.self, from: $0) } ?? .standard
        }
        set {
            withMutation(keyPath: \.deskCameraMatLayout) {
                defaults.set(try? JSONEncoder().encode(newValue), forKey: "deskCameraMatLayout")
            }
        }
    }

    /// The part of the picture that the desk camera's 2x zoom shows
    var deskCameraZoomArea: DeskCameraZoomArea {
        get {
            access(keyPath: \.deskCameraZoomArea)
            return DeskCameraZoomArea(
                x: defaults.object(forKey: "deskCameraZoomX") as? Double ?? 0.5,
                y: defaults.object(forKey: "deskCameraZoomY") as? Double ?? 0.5
            )
        }
        set {
            withMutation(keyPath: \.deskCameraZoomArea) {
                defaults.set(newValue.x, forKey: "deskCameraZoomX")
                defaults.set(newValue.y, forKey: "deskCameraZoomY")
            }
        }
    }

    var deskCameraMode: DeskCameraMode {
        get {
            access(keyPath: \.deskCameraMode)
            return defaults.string(forKey: "deskCameraMode").flatMap(DeskCameraMode.init) ?? .video
        }
        set {
            withMutation(keyPath: \.deskCameraMode) {
                defaults.set(newValue.rawValue, forKey: "deskCameraMode")
            }
        }
    }

    var deskCameraTimelapseSpeed: DeskCameraTimelapseSpeed {
        get {
            access(keyPath: \.deskCameraTimelapseSpeed)
            return DeskCameraTimelapseSpeed(rawValue: defaults.integer(forKey: "deskCameraTimelapseSpeed")) ?? .x30
        }
        set {
            withMutation(keyPath: \.deskCameraTimelapseSpeed) {
                defaults.set(newValue.rawValue, forKey: "deskCameraTimelapseSpeed")
            }
        }
    }

    /// How far the desk camera's picture is turned clockwise, in 90-degree steps from 0 to 3
    var deskCameraQuarterTurns: Int {
        get {
            access(keyPath: \.deskCameraQuarterTurns)
            return defaults.integer(forKey: "deskCameraQuarterTurns") & 3
        }
        set {
            withMutation(keyPath: \.deskCameraQuarterTurns) {
                defaults.set(newValue & 3, forKey: "deskCameraQuarterTurns")
            }
        }
    }

    /// How much longer the desk camera's picture takes to arrive than the microphone's sound,
    /// in seconds. The default was found by filming claps with a Samsung A16.
    var deskCameraVideoDelay: Double {
        get {
            access(keyPath: \.deskCameraVideoDelay)
            return defaults.object(forKey: "deskCameraVideoDelay") as? Double ?? 0.085
        }
        set {
            withMutation(keyPath: \.deskCameraVideoDelay) {
                defaults.set(newValue, forKey: "deskCameraVideoDelay")
            }
        }
    }

    /// How the phone compresses its picture, following the codec and quality chosen for screen recordings.
    ///
    /// The bitrates are the desk camera's own, since a camera's picture needs others than a screen.
    /// The phone can't make ProRes, so that gives its best H.264.
    var deskCameraEncoding: DeskCameraEncoding {
        switch (videoCodec, videoQuality) {
        case (.h264, .low): DeskCameraEncoding(codec: .h264, bitRate: 3_000_000)
        case (.h264, .medium): DeskCameraEncoding(codec: .h264, bitRate: 5_000_000)
        case (.hevc, .low): DeskCameraEncoding(codec: .hevc, bitRate: 2_000_000)
        case (.hevc, .medium): DeskCameraEncoding(codec: .hevc, bitRate: 4_000_000)
        case (.hevc, .high): DeskCameraEncoding(codec: .hevc, bitRate: 8_000_000)
        case (.h264, .high), (.proRes422, _), (.proRes4444, _):
            DeskCameraEncoding(codec: .h264, bitRate: 16_000_000)
        }
    }

    /// How the Mac compresses the frame around the mat.
    ///
    /// It needs less than the phone does for the same picture. On real footage, 3 Mbps of H.264 and
    /// 2 Mbps of H.265 looked the same as 60, so 20 minutes take about half a gigabyte or less.
    var deskCameraMatEncoding: DeskCameraEncoding {
        switch (videoCodec, videoQuality) {
        case (.hevc, .low): DeskCameraEncoding(codec: .hevc, bitRate: 1_500_000)
        case (.hevc, .medium): DeskCameraEncoding(codec: .hevc, bitRate: 2_000_000)
        case (.hevc, .high): DeskCameraEncoding(codec: .hevc, bitRate: 4_000_000)
        case (.h264, .low): DeskCameraEncoding(codec: .h264, bitRate: 2_000_000)
        case (.h264, .medium): DeskCameraEncoding(codec: .h264, bitRate: 3_000_000)
        case (.h264, .high), (.proRes422, _), (.proRes4444, _):
            DeskCameraEncoding(codec: .h264, bitRate: 6_000_000)
        }
    }

    /// Returns the full output URL for a new desk recording
    func generateDeskCameraOutputURL() -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HH.mm.ss"
        let prefix = deskCameraMode == .timelapse ? "BetterCapture_Desk_Timelapse" : "BetterCapture_Desk"
        let filename = "\(prefix)_\(formatter.string(from: .now)).\(containerFormat.fileExtension)"
        return Self.availableURL(for: outputDirectory.appending(path: filename))
    }
}
