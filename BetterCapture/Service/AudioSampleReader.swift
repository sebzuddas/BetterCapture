//
//  AudioSampleReader.swift
//  BetterCapture
//

import Accelerate
import CoreMedia

/// Reads linear PCM of the kinds microphones deliver
nonisolated enum AudioSampleReader {

    /// Every sample of every channel in `-1...1`, or `nil` if the format isn't supported
    static func channels(of sampleBuffer: CMSampleBuffer) -> [[Float]]? {
        guard let format = sampleBuffer.formatDescription?.audioStreamBasicDescription,
              format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsBigEndian == 0 else { return nil }

        let isFloat = format.mFormatFlags & kAudioFormatFlagIsFloat != 0

        return try? sampleBuffer.withAudioBufferList { bufferList, _ -> [[Float]]? in
            var channels: [[Float]] = []

            // Non-interleaved audio has a buffer per channel, interleaved audio one for all
            for buffer in bufferList {
                let channelCount = max(Int(buffer.mNumberChannels), 1)
                let bytesPerSample = Int(format.mBytesPerFrame)
                    / (bufferList.count > 1 ? 1 : max(Int(format.mChannelsPerFrame), 1))
                guard bytesPerSample > 0 else { return nil }

                let data = UnsafeRawBufferPointer(start: buffer.mData, count: Int(buffer.mDataByteSize))
                guard let samples = samples(in: data, bytesPerSample: bytesPerSample, isFloat: isFloat) else {
                    return nil
                }
                for channel in 0..<channelCount {
                    channels.append(stride(from: channel, to: samples.count, by: channelCount).map { samples[$0] })
                }
            }
            return channels
        }
    }

    private static func samples(in data: UnsafeRawBufferPointer, bytesPerSample: Int, isFloat: Bool) -> [Float]? {
        switch (bytesPerSample, isFloat) {
        case (4, true):
            Array(data.bindMemory(to: Float.self))
        case (2, false):
            data.bindMemory(to: Int16.self).map { Float($0) / 0x8000 }
        case (3, false):
            // Packed 24-bit samples, which USB audio interfaces deliver
            stride(from: 0, to: data.count - 2, by: 3).map { index in
                let bits = UInt32(data[index]) << 8 | UInt32(data[index + 1]) << 16 | UInt32(data[index + 2]) << 24
                return Float(Int32(bitPattern: bits)) / 0x8000_0000
            }
        case (4, false):
            data.bindMemory(to: Int32.self).map { Float($0) / 0x8000_0000 }
        default:
            nil
        }
    }
}
