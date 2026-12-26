//
//  SettingsStore+MicrophoneMeter.swift
//  BetterCapture
//

import Foundation

extension SettingsStore {

    /// The level in dBFS below which each microphone counts as silent, by device ID
    var microphoneSilenceThresholds: [String: Float] {
        get {
            access(keyPath: \.microphoneSilenceThresholds)
            return defaults.dictionary(forKey: "microphoneSilenceThresholds") as? [String: Float] ?? [:]
        }
        set {
            withMutation(keyPath: \.microphoneSilenceThresholds) {
                defaults.set(newValue, forKey: "microphoneSilenceThresholds")
            }
        }
    }

    /// The silence threshold of a microphone, saving the measured starting value the first time
    func silenceThreshold(forMicrophone deviceID: String) -> Float {
        if let threshold = microphoneSilenceThresholds[deviceID] {
            return threshold
        }
        microphoneSilenceThresholds[deviceID] = MicrophoneMeter.defaultSilenceThreshold
        return MicrophoneMeter.defaultSilenceThreshold
    }
}
