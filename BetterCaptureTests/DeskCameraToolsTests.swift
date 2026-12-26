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
    @Test(arguments: DeskCameraLens.allCases)
    func keepsServerCommandShort(lens: DeskCameraLens) {
        let command = DeskCameraScrcpyCommand(
            version: "5.2", connectionID: DeskCameraScrcpyCommand.makeConnectionID(),
            options: DeskCameraOptions(lens: lens, isZoomed: true, isTorchOn: true))
        #expect(command.serverCommand.joined(separator: " ").count <= 253)
    }

    @Test func recognisesBusyCamera() {
        #expect(DeskCameraServerProcess.reportsCameraInUse("CameraAccessException: CAMERA_IN_USE (4)"))
        #expect(!DeskCameraServerProcess.reportsCameraInUse("[server] INFO: Using camera '0'"))
    }
}
