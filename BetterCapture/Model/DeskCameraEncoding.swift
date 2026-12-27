//
//  DeskCameraEncoding.swift
//  BetterCapture
//

/// How the phone compresses its picture, which is also how it ends up in the file
nonisolated struct DeskCameraEncoding: Equatable, Sendable {

    enum Codec: Sendable {
        case h264
        case hevc
    }

    var codec = Codec.h264
    /// In bits per second. The phone doesn't go much below 3 to 4 million.
    var bitRate = 5_000_000
}
