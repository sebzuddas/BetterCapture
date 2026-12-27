//
//  DeskCameraFrame.swift
//  BetterCapture
//

import CoreMedia

/// One encoded picture from the phone.
///
/// Only the buffers' contents are shared between threads, and those never change once
/// the frame exists, which is what makes this type `Sendable`.
nonisolated struct DeskCameraFrame: @unchecked Sendable {
    /// The picture as length-prefixed H.264 or H.265
    let data: CMBlockBuffer
    let format: CMVideoFormatDescription
    let isKeyFrame: Bool
    /// When the picture was taken, on the phone's clock
    let phoneTime: CMTime
    /// When the picture reached the Mac, on the Mac's host clock
    let arrivalTime: CMTime

    /// - Parameter showsImmediately: Makes a display layer show the picture as soon as it can
    func sampleBuffer(at presentationTime: CMTime, showsImmediately: Bool = false) throws -> CMSampleBuffer {
        let sampleBuffer = try CMSampleBuffer(
            dataBuffer: data,
            formatDescription: format,
            numSamples: 1,
            sampleTimings: [CMSampleTimingInfo(
                duration: .invalid,
                presentationTimeStamp: presentationTime,
                decodeTimeStamp: .invalid
            )],
            sampleSizes: [data.dataLength]
        )
        sampleBuffer.sampleAttachments[0][.notSync] = !isKeyFrame
        if showsImmediately {
            sampleBuffer.sampleAttachments[0][.displayImmediately] = true
        }
        return sampleBuffer
    }
}
