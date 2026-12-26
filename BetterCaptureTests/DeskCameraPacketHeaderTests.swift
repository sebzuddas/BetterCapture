//
//  DeskCameraPacketHeaderTests.swift
//  BetterCaptureTests
//

import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraPacketHeaderTests {

    private func header(flagsAndTime: UInt64, size: UInt32) -> Data {
        var data = withUnsafeBytes(of: flagsAndTime.bigEndian) { Data($0) }
        withUnsafeBytes(of: size.bigEndian) { data.append(contentsOf: $0) }
        return data
    }

    @Test func readsConfigPacket() {
        let header = DeskCameraPacketHeader(header(flagsAndTime: 1 << 62, size: 30))
        #expect(header?.kind == .config)
        #expect(header?.payloadSize == 30)
    }

    @Test func readsKeyFrameWithoutFlagInTimestamp() {
        let header = DeskCameraPacketHeader(header(flagsAndTime: 1 << 61 | 123_456_789_012, size: 70_000))
        #expect(header?.kind == .frame(isKeyFrame: true, microseconds: 123_456_789_012))
        #expect(header?.payloadSize == 70_000)
    }

    @Test func readsOrdinaryFrame() {
        let header = DeskCameraPacketHeader(header(flagsAndTime: 33_333, size: 1))
        #expect(header?.kind == .frame(isKeyFrame: false, microseconds: 33_333))
    }

    @Test func rejectsUnexpectedData() {
        #expect(DeskCameraPacketHeader(header(flagsAndTime: 1 << 63, size: 30)) == nil)
        #expect(DeskCameraPacketHeader(header(flagsAndTime: 0, size: 0)) == nil)
        #expect(DeskCameraPacketHeader(header(flagsAndTime: 0, size: .max)) == nil)
        #expect(DeskCameraPacketHeader(Data(repeating: 0, count: 11)) == nil)
    }
}
