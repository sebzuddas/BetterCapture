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

    /// Returns the full output URL for a new desk recording
    func generateDeskCameraOutputURL() -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HH.mm.ss"
        let filename = "BetterCapture_Desk_\(formatter.string(from: .now)).mov"
        return Self.availableURL(for: outputDirectory.appending(path: filename))
    }
}
