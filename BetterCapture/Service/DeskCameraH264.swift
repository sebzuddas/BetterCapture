//
//  DeskCameraH264.swift
//  BetterCapture
//

import CoreMedia

/// Converts the phone's Annex B H.264 to the length-prefixed form Apple's video APIs use
nonisolated enum DeskCameraH264 {

    private static let sequenceParameterSet: UInt8 = 7
    private static let pictureParameterSet: UInt8 = 8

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

    /// The format described by a config packet, or `nil` if it lacks a usable SPS and PPS
    static func formatDescription(from config: Data) -> CMVideoFormatDescription? {
        let units = nalUnits(in: config)
        guard let sps = units.first(where: { $0[$0.startIndex] & 0x1F == sequenceParameterSet }),
              let pps = units.first(where: { $0[$0.startIndex] & 0x1F == pictureParameterSet }) else { return nil }

        return try? CMVideoFormatDescription(h264ParameterSets: [sps, pps], nalUnitHeaderLength: 4)
    }

    /// Copies data into a block buffer that owns its memory
    static func blockBuffer(with data: Data) throws -> CMBlockBuffer {
        let buffer = try CMBlockBuffer(length: data.count, flags: .assureMemoryNow)
        try data.withUnsafeBytes { try buffer.replaceDataBytes(with: $0) }
        return buffer
    }
}
