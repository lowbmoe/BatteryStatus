import Foundation

/// Byte order used for SMC integer types.
///
/// On Apple Silicon the battery / charger keys this tool reads store integers
/// little-endian (verified on MacBookPro18,3: `B0AV` bytes `89 30` = 12425 mV).
/// Intel SMCs use big-endian. `flt ` values are native little-endian floats.
public enum SMCByteOrder: Sendable {
    case little
    case big

    public static var platformDefault: SMCByteOrder {
        #if arch(arm64)
        return .little
        #else
        return .big
        #endif
    }
}

/// One raw value read from the SMC.
public struct SMCValue: Sendable, Equatable {
    public let key: String
    /// Four-character type code, e.g. `"flt "`, `"ui16"`, `"si32"`.
    public let type: String
    public let bytes: [UInt8]

    public init(key: String, type: String, bytes: [UInt8]) {
        self.key = key
        self.type = type
        self.bytes = bytes
    }

    /// Numeric value, or nil when the type is not numeric or the payload is too short.
    public func doubleValue(byteOrder: SMCByteOrder = .platformDefault) -> Double? {
        SMCDecoder.decode(type: type, bytes: bytes, byteOrder: byteOrder)
    }

    public var hexString: String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}

public enum SMCDecoder {
    public static func decode(type: String, bytes: [UInt8], byteOrder: SMCByteOrder) -> Double? {
        func unsigned(_ count: Int) -> UInt64? {
            guard bytes.count >= count else { return nil }
            let slice = bytes.prefix(count)
            let ordered: [UInt8] = byteOrder == .little ? Array(slice.reversed()) : Array(slice)
            return ordered.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        }

        switch type {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let bits = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
            let value = Double(Float(bitPattern: bits))
            return value.isFinite ? value : nil
        case "ui8 ", "flag":
            return bytes.first.map { Double($0) }
        case "si8 ":
            return bytes.first.map { Double(Int8(bitPattern: $0)) }
        case "ui16":
            return unsigned(2).map { Double($0) }
        case "si16":
            return unsigned(2).map { Double(Int16(truncatingIfNeeded: $0)) }
        case "ui32":
            return unsigned(4).map { Double($0) }
        case "si32":
            return unsigned(4).map { Double(Int32(truncatingIfNeeded: $0)) }
        case "ui64":
            return unsigned(8).map { Double($0) }
        case "sp78":
            // Intel fixed point, always big-endian: signed 7.8
            guard bytes.count >= 2 else { return nil }
            let raw = Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
            return Double(raw) / 256
        case "fpe2":
            // Intel fixed point, always big-endian: unsigned 14.2
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4
        default:
            return nil
        }
    }
}
