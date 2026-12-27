//
//  DeskCameraFrameFixtures.swift
//  BetterCaptureTests
//

import CoreMedia
import CoreVideo
import Synchronization
import VideoToolbox
@testable import BetterCapture

/// Makes real H.264 or H.265 frames like the phone's, without a phone
enum DeskCameraFrameFixtures {

    /// Encodes gray frames, with timestamps that start at an arbitrary time like the phone's clock
    static func frames(
        count: Int,
        codec: CMVideoCodecType = kCMVideoCodecType_H264,
        keyFrameInterval: Int = 30,
        framesPerSecond: Int32 = 30,
        startTime: CMTime = CMTime(value: 5_000_000_000, timescale: 1_000_000)
    ) throws -> [DeskCameraFrame] {
        var session: VTCompressionSession?
        VTCompressionSessionCreate(
            allocator: nil, width: 640, height: 360, codecType: codec, encoderSpecification: nil,
            imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
            compressionSessionOut: &session
        )
        guard let session else { throw CocoaError(.featureUnsupported) }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(
            session, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: keyFrameInterval as CFNumber)

        let frames = Mutex<[DeskCameraFrame]>([])
        for index in 0..<count {
            var pixelBuffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 640, 360, kCVPixelFormatType_32BGRA, nil, &pixelBuffer)
            guard let pixelBuffer else { continue }
            CVPixelBufferLockBaseAddress(pixelBuffer, [])
            memset(
                CVPixelBufferGetBaseAddress(pixelBuffer), Int32(index % 256), CVPixelBufferGetDataSize(pixelBuffer))
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

            let time = startTime + CMTime(value: Int64(index), timescale: framesPerSecond)
            VTCompressionSessionEncodeFrame(
                session, imageBuffer: pixelBuffer, presentationTimeStamp: time, duration: .invalid,
                frameProperties: nil, infoFlagsOut: nil
            ) { _, _, sampleBuffer in
                guard let sampleBuffer, let data = sampleBuffer.dataBuffer,
                      let format = sampleBuffer.formatDescription else { return }
                let isKeyFrame = sampleBuffer.sampleAttachments[0][.notSync] as? Bool != true
                frames.withLock {
                    $0.append(DeskCameraFrame(
                        data: data, format: format, isKeyFrame: isKeyFrame,
                        phoneTime: sampleBuffer.presentationTimeStamp,
                        arrivalTime: sampleBuffer.presentationTimeStamp
                    ))
                }
            }
        }
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        return frames.withLock { $0 }
    }
}
