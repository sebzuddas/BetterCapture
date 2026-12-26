//
//  DeskCameraPacketHeader.swift
//  BetterCapture
//

import Foundation

/// The 12-byte header in front of every packet scrcpy sends: flags and timestamp, then the size
nonisolated struct DeskCameraPacketHeader: Equatable {

    enum Kind: Equatable {
        /// Holds the stream's SPS and PPS rather than a picture
        case config
        case frame(isKeyFrame: Bool, microseconds: Int64)
    }

    static let byteCount = 12

    /// Far more than any frame needs, so a larger size means the stream is out of step
    private static let maximumPayloadSize = 20_000_000

    private static let sessionFlag: UInt64 = 1 << 63
    private static let configFlag: UInt64 = 1 << 62
    private static let keyFrameFlag: UInt64 = 1 << 61

    let kind: Kind
    let payloadSize: Int

    /// Fails if the bytes can't be a header sent with the settings the app uses
    init?(_ data: Data) {
        guard data.count == Self.byteCount else { return nil }

        let flagsAndTime = data.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        let size = data.suffix(4).reduce(0) { $0 << 8 | Int($1) }

        guard flagsAndTime & Self.sessionFlag == 0, (1...Self.maximumPayloadSize).contains(size) else { return nil }

        if flagsAndTime & Self.configFlag != 0 {
            kind = .config
        } else {
            kind = .frame(
                isKeyFrame: flagsAndTime & Self.keyFrameFlag != 0,
                microseconds: Int64(flagsAndTime & (Self.keyFrameFlag - 1))
            )
        }
        payloadSize = size
    }
}
