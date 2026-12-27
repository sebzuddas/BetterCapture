//
//  DeskCameraToolsTests.swift
//  BetterCaptureTests
//

import Foundation
import Testing
@testable import BetterCapture

struct DeskCameraToolsTests {

    private static let header = "List of devices attached\n"

    @Test func findsAuthorisedPhone() throws {
        let list = Self.header + "emulator-5554 device\nABC123  device usb:1 model:SM_A166B\n\n"
        #expect(try DeskCameraTools.phone(inDeviceList: list) == "ABC123")
    }

    @Test func reportsUnauthorisedPhone() {
        #expect(throws: DeskCameraError.phoneNotAuthorised) {
            try DeskCameraTools.phone(inDeviceList: Self.header + "ABC123  unauthorized usb:1\n")
        }
    }

    @Test(arguments: ["", "ABC123  offline usb:1\n", "emulator-5554 device\n"])
    func reportsMissingPhone(devices: String) {
        #expect(throws: DeskCameraError.phoneNotConnected) {
            try DeskCameraTools.phone(inDeviceList: Self.header + devices)
        }
    }

    @Test func readsInstalledVersion() {
        #expect(DeskCameraTools.version(in: "scrcpy 5.2 <https://example.com>\n\nDependencies:") == "5.2")
        #expect(DeskCameraTools.version(in: "command not found") == nil)
    }

    /// A longer command crashes the phone's encoder, see ``DeskCameraScrcpyCommand/serverCommand``
    @Test(arguments: DeskCameraLens.allCases, [
        DeskCameraEncoding(codec: .h264, bitRate: 16_000_000), DeskCameraEncoding(codec: .hevc, bitRate: 8_000_000)
    ])
    func keepsServerCommandShort(lens: DeskCameraLens, encoding: DeskCameraEncoding) {
        let command = DeskCameraScrcpyCommand(
            version: "5.2",
            options: DeskCameraOptions(
                lens: lens, zoomArea: DeskCameraZoomArea(x: 1, y: 1), isTorchOn: true, encoding: encoding))
        #expect(command.serverCommand.joined(separator: " ").count <= 253)
    }

    @Test(arguments: [
        (DeskCameraLens.main, DeskCameraZoomArea(), "camera_size=3840x2160", "crop=1920:1080:960:540"),
        (.main, DeskCameraZoomArea(x: 0, y: 1), "camera_size=3840x2160", "crop=1920:1080:0:1080"),
        (.ultrawide, DeskCameraZoomArea(x: 1, y: 0.2511), "camera_size=2560x1440", "crop=1280:720:1280:180")
    ])
    func cutsOutTheZoomArea(lens: DeskCameraLens, area: DeskCameraZoomArea, size: String, crop: String) {
        let command = DeskCameraScrcpyCommand(version: "5.2", options: DeskCameraOptions(lens: lens, zoomArea: area))
        #expect(command.serverCommand.contains(size))
        #expect(command.serverCommand.contains(crop))
    }

    @Test func sendsTheWholePictureForTheMat() {
        let command = DeskCameraScrcpyCommand(version: "5.2", options: DeskCameraOptions(lens: .main, isWholePicture: true))
        #expect(command.serverCommand.contains("camera_size=3840x2160"))
        #expect(!command.serverCommand.contains { $0.hasPrefix("crop=") })
    }

    @Test func recognisesBusyCamera() {
        #expect(DeskCameraServerProcess.reportsCameraInUse("CameraAccessException: CAMERA_IN_USE (4)"))
        #expect(!DeskCameraServerProcess.reportsCameraInUse("[server] INFO: Using camera '0'"))
    }
}
