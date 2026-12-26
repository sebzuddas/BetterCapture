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

    /// Returns the full output URL for a new desk recording
    func generateDeskCameraOutputURL() -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HH.mm.ss"
        let prefix = deskCameraMode == .timelapse ? "BetterCapture_Desk_Timelapse" : "BetterCapture_Desk"
        let filename = "\(prefix)_\(formatter.string(from: .now)).mov"
        return Self.availableURL(for: outputDirectory.appending(path: filename))
    }
}
