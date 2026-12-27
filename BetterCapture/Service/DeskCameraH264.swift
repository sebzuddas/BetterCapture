//
//  DeskCameraH264.swift
//  BetterCapture
//

import CoreMedia

/// Converts the phone's Annex B H.264 or H.265 to the length-prefixed form Apple's video APIs use
nonisolated enum DeskCameraH264 {

    private static let sequenceParameterSet: UInt8 = 7
    private static let pictureParameterSet: UInt8 = 8
    /// H.265's video, sequence and picture parameter sets
    private static let hevcParameterSets: [UInt8] = [32, 33, 34]

    /// The NAL units in Annex B data, without their start codes
    static func nalUnits(in data: Data) -> [Data] {
        let bytes = [UInt8](data)
        var units: [Data] = []
        var unitStart: Int?
        var index = 0

        func endUnit(at end: Int) {
            guard let start = unitStart else { return }
            // A NAL unit never ends in a zero byte, so those belong to the next start code
            var end = end
            while end > start, bytes[end - 1] == 0 { end -= 1 }
            if end > start { units.append(Data(bytes[start..<end])) }
        }

        while index + 2 < bytes.count {
            if bytes[index + 2] > 1 {
                index += 3
            } else if bytes[index] == 0, bytes[index + 1] == 0, bytes[index + 2] == 1 {
                endUnit(at: index)
                index += 3
                unitStart = index
            } else {
                index += 1
            }
        }
        endUnit(at: bytes.count)
        return units
    }

    /// The NAL units of Annex B data, each behind its length as a 4-byte big-endian number
    static func lengthPrefixed(_ data: Data) -> Data {
        nalUnits(in: data).reduce(into: Data(capacity: data.count + 16)) { result, unit in
            withUnsafeBytes(of: UInt32(unit.count).bigEndian) { result.append(contentsOf: $0) }
            result.append(unit)
        }
    }

    /// The format described by a config packet, or `nil` if it lacks a usable parameter set
    static func formatDescription(
        from config: Data, codec: DeskCameraEncoding.Codec = .h264
    ) -> CMVideoFormatDescription? {
        let units = nalUnits(in: config)

        switch codec {
        case .h264:
            let sets = [sequenceParameterSet, pictureParameterSet].compactMap { type in
                units.first { $0[$0.startIndex] & 0x1F == type }
            }
            guard sets.count == 2 else { return nil }
            return try? CMVideoFormatDescription(h264ParameterSets: sets, nalUnitHeaderLength: 4)
        case .hevc:
            let sets = hevcParameterSets.compactMap { type in
                units.first { $0[$0.startIndex] >> 1 & 0x3F == type }
            }
            guard sets.count == hevcParameterSets.count else { return nil }
            return try? CMVideoFormatDescription(hevcParameterSets: sets, nalUnitHeaderLength: 4)
        }
    }

    /// Copies data into a block buffer that owns its memory
    static func blockBuffer(with data: Data) throws -> CMBlockBuffer {
        let buffer = try CMBlockBuffer(length: data.count, flags: .assureMemoryNow)
        try data.withUnsafeBytes { try buffer.replaceDataBytes(with: $0) }
        return buffer
    }
}
