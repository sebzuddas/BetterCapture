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

    @Test func readsParameterSetsBack() throws {
        let format = try #require(DeskCameraH264.formatDescription(from: Self.config))
        #expect(format.mediaSubType == .h264)
        #expect(format.dimensions.width == 1920)
        #expect(format.dimensions.height == 1080)
        #expect(format.parameterSets.map { Data($0) } == [Self.sps, Self.pps])
    }
}
