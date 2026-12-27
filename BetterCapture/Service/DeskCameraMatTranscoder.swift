//
//  DeskCameraMatTranscoder.swift
//  BetterCapture
//

import CoreImage
import CoreMedia
import CoreVideo
import OSLog
import Synchronization
import VideoToolbox

/// Cuts the frame around the mat out of the phone's 4K pictures, and encodes it again at 1080 x 1920.
///
/// The frames it hands out look like the phone's own, so they are recorded in the same way.
nonisolated final class DeskCameraMatTranscoder: Sendable {

    /// Upright 9:16. The frame around the mat has hardly more detail than this, even in 4K
    static let size = CGSize(width: 1080, height: 1920)

    /// The sessions are only touched with the lock held
    private struct Decoder: @unchecked Sendable {
        var session: VTDecompressionSession?
        /// Pictures build on each other, so decoding has to begin at a key frame
        var needsKeyFrame = true
        var keyFrameCount = 0
        var isFinished = false
    }

    private struct Encoder: @unchecked Sendable {
        var session: VTCompressionSession?
        let context = CIContext(options: [.workingColorSpace: NSNull(), .cacheIntermediates: false])
        /// Where the frame should be, and where it is on its way there
        var target: CGRect
        var current: CGRect
        var lastTime: Double?
    }

    /// What the phone films in
    private static let colors = [
        kCVImageBufferColorPrimariesKey: kCVImageBufferColorPrimaries_ITU_R_709_2,
        kCVImageBufferTransferFunctionKey: kCVImageBufferTransferFunction_ITU_R_709_2,
        kCVImageBufferYCbCrMatrixKey: kCVImageBufferYCbCrMatrix_ITU_R_709_2
    ]
    /// The mat is looked for less often than there are pictures, so the frame glides in between, in seconds
    private static let glideTime = 0.05

    private let quarterTurns: Int
    private let encoding: DeskCameraEncoding
    private let keyFrameInterval: Int
    private let output: @Sendable (DeskCameraFrame, _ clockOffset: Double) -> Void
    private let decoder = Mutex(Decoder())
    private let encoder: Mutex<Encoder>

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BetterCapture",
        category: "DeskCameraMatTranscoder"
    )

    /// - Parameters:
    ///   - frame: The part to begin with, in pixels of the whole picture
    ///   - keyFrameInterval: How many of the phone's key frames, one a second, make one key frame
    ///   - output: Receives the new frames in order
    init(
        frame: CGRect, quarterTurns: Int, encoding: DeskCameraEncoding, keyFrameInterval: Int = 2,
        output: @escaping @Sendable (DeskCameraFrame, _ clockOffset: Double) -> Void
    ) {
        self.quarterTurns = quarterTurns
        self.encoding = encoding
        self.keyFrameInterval = keyFrameInterval
        self.output = output
        encoder = Mutex(Encoder(target: frame, current: frame))
    }

    /// Moves the frame, in pixels of the whole picture
    func follow(_ frame: CGRect) {
        encoder.withLock { $0.target = frame }
    }

    /// Takes the phone's next frame. None may be left out, since later ones build on them.
    func add(_ frame: DeskCameraFrame, clockOffset: Double) {
        decoder.withLock { decoder in
            guard !decoder.isFinished, frame.isKeyFrame || !decoder.needsKeyFrame,
                  let sampleBuffer = try? frame.sampleBuffer(at: frame.phoneTime) else { return }
            if decoder.session == nil {
                let status = VTDecompressionSessionCreate(
                    allocator: nil, formatDescription: frame.format, decoderSpecification: nil,
                    imageBufferAttributes: [
                        kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                        kCVPixelBufferMetalCompatibilityKey: true
                    ] as CFDictionary,
                    outputCallback: nil, decompressionSessionOut: &decoder.session)
                if status != noErr { logger.error("Failed to create a decoder: \(status)") }
            }
            guard let session = decoder.session else { return }
            decoder.needsKeyFrame = false
            let isKeyFrame = frame.isKeyFrame && decoder.keyFrameCount.isMultiple(of: keyFrameInterval)
            if frame.isKeyFrame { decoder.keyFrameCount += 1 }

            let status = VTDecompressionSessionDecodeFrame(
                session, sampleBuffer: sampleBuffer, flags: [._EnableAsynchronousDecompression], infoFlagsOut: nil
            ) { [weak self] _, _, pixels, _, _ in
                guard let self, let pixels else { return }
                self.encode(pixels, of: frame, asKeyFrame: isKeyFrame, clockOffset: clockOffset)
            }
            if status != noErr {
                logger.error("Failed to decode a frame: \(status)")
                VTDecompressionSessionInvalidate(session)
                (decoder.session, decoder.needsKeyFrame) = (nil, true)
                // The next one has to be a key frame here as well
                decoder.keyFrameCount = 0
            }
        }
    }

    /// Hands out everything that is still being worked on
    @concurrent
    func finish() async {
        decoder.withLock { decoder in
            decoder.isFinished = true
            guard let session = decoder.session else { return }
            VTDecompressionSessionWaitForAsynchronousFrames(session)
            VTDecompressionSessionInvalidate(session)
            decoder.session = nil
        }
        encoder.withLock { encoder in
            guard let session = encoder.session else { return }
            VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(session)
            encoder.session = nil
        }
    }

    // MARK: - Private

    private func encode(_ pixels: CVPixelBuffer, of frame: DeskCameraFrame, asKeyFrame: Bool, clockOffset: Double) {
        encoder.withLock { encoder in
            if encoder.session == nil { encoder.session = makeSession() }
            guard let session = encoder.session, let pool = VTCompressionSessionGetPixelBufferPool(session) else { return }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { return }

            Self.glide(&encoder, to: frame.phoneTime.seconds)
            // Said for both, so that the colours stay as the phone sent them
            for pixels in [pixels, buffer] {
                for (key, value) in Self.colors { CVBufferSetAttachment(pixels, key, value, .shouldPropagate) }
            }
            let picture = CIImage(cvPixelBuffer: pixels)
            encoder.context.render(
                picture.transformed(by: Self.transform(
                    from: encoder.current, height: picture.extent.height, quarterTurns: quarterTurns)),
                to: buffer, bounds: CGRect(origin: .zero, size: Self.size), colorSpace: nil)

            let (output, arrivalTime) = (output, frame.arrivalTime)
            VTCompressionSessionEncodeFrame(
                session, imageBuffer: buffer, presentationTimeStamp: frame.phoneTime, duration: .invalid,
                frameProperties: [kVTEncodeFrameOptionKey_ForceKeyFrame: asKeyFrame] as CFDictionary, infoFlagsOut: nil
            ) { _, _, sample in
                guard let sample, let data = sample.dataBuffer, let format = sample.formatDescription else { return }
                let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
                output(DeskCameraFrame(
                    data: data, format: format,
                    isKeyFrame: attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool != true,
                    phoneTime: sample.presentationTimeStamp, arrivalTime: arrivalTime
                ), clockOffset)
            }
        }
    }

    private static func glide(_ encoder: inout Encoder, to time: Double) {
        let (current, target) = (encoder.current, encoder.target)
        let share = 1 - exp(-max(time - (encoder.lastTime ?? time), 0) / glideTime)
        encoder.lastTime = time
        // A resting frame has to be truly still, which also keeps the file small
        encoder.current = current.distance(to: target) < 0.5 ? target : current.moved(towards: target, by: share)
    }

    /// Puts a part of the picture upright into the whole output. Core Image counts from the bottom.
    static func transform(from frame: CGRect, height: Double, quarterTurns: Int) -> CGAffineTransform {
        let matFrame = DeskCameraMatFrame(rect: frame)
        func place(_ x: Double, _ y: Double) -> CGPoint {
            let point = matFrame.position(of: CGPoint(x: x, y: height - y), quarterTurns: quarterTurns)
            return CGPoint(x: point.x * size.width, y: (1 - point.y) * size.height)
        }
        let (origin, right, up) = (place(0, 0), place(1, 0), place(0, 1))
        return CGAffineTransform(
            a: right.x - origin.x, b: right.y - origin.y, c: up.x - origin.x, d: up.y - origin.y,
            tx: origin.x, ty: origin.y)
    }

    private func makeSession() -> VTCompressionSession? {
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil, width: Int32(Self.size.width), height: Int32(Self.size.height),
            codecType: encoding.codec == .hevc ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                kCVPixelBufferMetalCompatibilityKey: true
            ] as CFDictionary,
            compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &session)
        guard let session else {
            logger.error("Failed to create an encoder: \(status)")
            return nil
        }
        for (key, value) in [
            kVTCompressionPropertyKey_RealTime: true,
            // The recorder takes frames in the order in which they were filmed
            kVTCompressionPropertyKey_AllowFrameReordering: false,
            kVTCompressionPropertyKey_ColorPrimaries: kCMFormatDescriptionColorPrimaries_ITU_R_709_2,
            kVTCompressionPropertyKey_TransferFunction: kCMFormatDescriptionTransferFunction_ITU_R_709_2,
            kVTCompressionPropertyKey_YCbCrMatrix: kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2,
            kVTCompressionPropertyKey_ExpectedFrameRate: 30,
            kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration: 10,
            kVTCompressionPropertyKey_AverageBitRate: encoding.bitRate,
            // Bytes per second, so that movement can't make the file balloon
            kVTCompressionPropertyKey_DataRateLimits: [encoding.bitRate / 8 * 3 / 2, 1],
            kVTCompressionPropertyKey_ProfileLevel: encoding.codec == .hevc
                ? kVTProfileLevel_HEVC_Main_AutoLevel : kVTProfileLevel_H264_High_AutoLevel
        ] as [CFString: Any] {
            let status = VTSessionSetProperty(session, key: key, value: value as CFTypeRef)
            if status != noErr { logger.error("Failed to set \(key): \(status)") }
        }
        return session
    }
}
