//
//  CMSampleBuffer+Mono.swift
//  BetterCapture
//

import Accelerate
import AVFoundation

nonisolated extension CMSampleBuffer {

    /// All channels added together, the same on the left and the right.
    ///
    /// Audio interfaces often deliver a microphone on only the left of a stereo pair. The
    /// channels are added rather than averaged, since averaging with a silent one would
    /// halve the volume. There are two channels because the writer makes a single one 3 dB
    /// quieter when it spreads it over both sides. Returns the buffer unchanged if it can't be mixed.
    func mixedToMono() -> CMSampleBuffer {
        guard let source = formatDescription?.audioStreamBasicDescription, source.mChannelsPerFrame > 1,
              let channels = AudioSampleReader.channels(of: self), let first = channels.first,
              let format = AVAudioFormat(standardFormatWithSampleRate: source.mSampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(first.count)),
              let output = buffer.floatChannelData else { return self }

        let mix = vDSP.clip(channels.dropFirst().reduce(first) { vDSP.add($0, $1) }, to: -1...1)
        buffer.frameLength = AVAudioFrameCount(mix.count)
        for side in 0..<2 { output[side].update(from: mix, count: mix.count) }
        return buffer.makeSampleBuffer(at: presentationTimeStamp, formatDescription: format.formatDescription) ?? self
    }
}
