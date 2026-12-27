//
//  DeskCameraEncoding.swift
//  BetterCapture
//

/// How the picture is compressed in the file. The phone does it, except in Mat mode, where the Mac does.
nonisolated struct DeskCameraEncoding: Equatable, Sendable {

    enum Codec: Sendable {
        case h264
        case hevc
    }

    var codec = Codec.h264
    /// In bits per second. The phone doesn't go much below 3 to 4 million.
    var bitRate = 5_000_000
}
