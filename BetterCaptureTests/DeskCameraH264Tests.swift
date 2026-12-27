//
//  DeskCameraH264Tests.swift
//  BetterCaptureTests
//

import CoreMedia
import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraH264Tests {

    /// The parameter sets the phone sends for 1920x1080
    private static let sps = Data([
        0x67, 0x64, 0x00, 0x2A, 0xAC, 0xB4, 0x03, 0xC0, 0x11, 0x3F, 0x2C, 0xD4, 0x04, 0x18, 0x04, 0x1E, 0x2C, 0x5D, 0x40
    ])
    private static let pps = Data([0x68, 0xEE, 0x0D, 0x83])
    private static let config = Data([0, 0, 0, 1]) + sps + Data([0, 0, 0, 1]) + pps

    @Test func splitsLongAndShortStartCodes() {
        let data = Data([0, 0, 0, 1, 0x65, 1, 2, 0, 0, 1, 0x41, 3])
        #expect(DeskCameraH264.nalUnits(in: data) == [Data([0x65, 1, 2]), Data([0x41, 3])])
    }

    @Test func keepsZerosInsideUnits() {
        let data = Data([0, 0, 0, 1, 0x65, 0, 0, 3, 1, 0, 9])
        #expect(DeskCameraH264.nalUnits(in: data) == [Data([0x65, 0, 0, 3, 1, 0, 9])])
    }

    @Test func findsNothingWithoutStartCode() {
        #expect(DeskCameraH264.nalUnits(in: Data([1, 2, 3, 4])).isEmpty)
        #expect(DeskCameraH264.nalUnits(in: Data()).isEmpty)
    }

    @Test func prefixesUnitsWithTheirLength() {
        let data = Data([0, 0, 0, 1, 0x65, 1, 2, 0, 0, 1, 0x41, 3])
        #expect(DeskCameraH264.lengthPrefixed(data) == Data([0, 0, 0, 3, 0x65, 1, 2, 0, 0, 0, 2, 0x41, 3]))
    }

    @Test func rejectsConfigWithoutPictureParameters() {
        #expect(DeskCameraH264.formatDescription(from: Data([0, 0, 0, 1]) + Self.sps) == nil)
    }

    /// What the phone sends for 1920x1080 in H.265
    @Test func readsHEVCConfig() throws {
        let vps = Data([
            0x40, 0x01, 0x0C, 0x01, 0xFF, 0xFF, 0x01, 0x60, 0x00, 0x00, 0x03, 0x00, 0x00, 0x03, 0x00, 0x00,
            0x03, 0x00, 0x00, 0x03, 0x00, 0x99, 0x2C, 0x09
        ])
        let sps = Data([
            0x42, 0x01, 0x01, 0x01, 0x60, 0x00, 0x00, 0x03, 0x00, 0x00, 0x03, 0x00, 0x00, 0x03, 0x00, 0x00,
            0x03, 0x00, 0x99, 0xA0, 0x03, 0xC0, 0x80, 0x11, 0x07, 0xCB, 0xA2, 0xD2, 0x5C, 0x12, 0xEE, 0x6A,
            0x02, 0x02, 0x02, 0x01
        ])
        let pps = Data([0x44, 0x01, 0xC0, 0x66, 0x2B, 0x03, 0xB1, 0x90])
        let startCode = Data([0, 0, 0, 1])
        let config = startCode + vps + startCode + sps + startCode + pps

        let format = try #require(DeskCameraH264.formatDescription(from: config, codec: .hevc))
        #expect(format.mediaSubType == .hevc)
        #expect(format.dimensions.width == 1920)
        #expect(format.dimensions.height == 1080)
        #expect(DeskCameraH264.formatDescription(from: startCode + vps + startCode + sps, codec: .hevc) == nil)
    }

    @Test func readsParameterSetsBack() throws {
        let format = try #require(DeskCameraH264.formatDescription(from: Self.config))
        #expect(format.mediaSubType == .h264)
        #expect(format.dimensions.width == 1920)
        #expect(format.dimensions.height == 1080)
        #expect(format.parameterSets.map { Data($0) } == [Self.sps, Self.pps])
    }
}
