import Foundation

/// Decodes `AdapterDetails.FamilyCode` from IOKit `IOPM.h` (`kIOPSFamilyCode*`).
public enum AdapterFamilyCode {
    public static func name(_ raw: Int) -> String? {
        switch UInt32(truncatingIfNeeded: raw) {
        case 0x0000_0000: return "Disconnected"
        case 0xE000_02C7: return "Unsupported"
        case 0xE000_4000: return "USB Host"
        case 0xE000_4001: return "USB Host (Suspended)"
        case 0xE000_4002: return "USB Device"
        case 0xE000_4003: return "USB Adapter"
        case 0xE000_4004: return "USB DCP"
        case 0xE000_4005: return "USB CDP"
        case 0xE000_4006: return "USB Charging Port"
        case 0xE000_4007: return "USB Unknown"
        case 0xE000_4008: return "USB-C Brick"
        case 0xE000_4009: return "USB-C"
        case 0xE000_400A: return "USB-C PD"
        case 0xE000_8000: return "FireWire"
        case 0xE002_4000: return "AC / MagSafe"
        case 0xE002_4001...0xE002_4004,
             0xE002_4006...0xE002_4008:
            return "Wireless"
        case 0xE002_4005: return "External Wired"
        case 0xE002_4009: return "Unsupported Region"
        default: return nil
        }
    }

    /// Returns true for wireless/inductive external family codes (`0xE0024001`–`0xE0024004`,
    /// `0xE0024006`–`0xE0024008`); `0xE0024005` is wired external power.
    public static func isWireless(_ raw: Int) -> Bool {
        switch UInt32(truncatingIfNeeded: raw) {
        case 0xE002_4001...0xE002_4004,
             0xE002_4006...0xE002_4008:
            return true
        default:
            return false
        }
    }
}

/// Decoded `ChargerData.NotChargingReason` bitmask (SMC `CHNC`).
/// Known status bits are named; any additional bits are preserved as a hex remainder.
public struct NotChargingReasons: OptionSet, Sendable, Hashable, Codable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public init(_ intValue: Int) {
        self.rawValue = UInt32(truncatingIfNeeded: intValue)
    }

    /// Bit 0 (`0x00000001`): battery is fully charged.
    public static let fullyCharged        = NotChargingReasons(rawValue: 1 << 0)
    /// Bit 7 (`0x00000080`): no external power connected.
    public static let disconnected        = NotChargingReasons(rawValue: 1 << 7)
    /// Bit 14 (`0x00004000`): charging held via SetBatt.
    public static let setBattHold         = NotChargingReasons(rawValue: 1 << 14)
    /// Bit 24 (`0x01000000`): charge / SoC limit reached.
    public static let chargeLimitReached  = NotChargingReasons(rawValue: 1 << 24)
    /// Bit 27 (`0x08000000`): shipping charge limit active.
    public static let shippingChargeLimit = NotChargingReasons(rawValue: 1 << 27)

    public static let knownMask: NotChargingReasons = [
        .fullyCharged, .disconnected, .setBattHold, .chargeLimitReached, .shippingChargeLimit,
    ]

    public var unknownBits: UInt32 {
        rawValue & ~Self.knownMask.rawValue
    }

    public var labels: [String] {
        var out: [String] = []
        if contains(.fullyCharged) { out.append("Fully Charged") }
        if contains(.disconnected) { out.append("Disconnected") }
        if contains(.setBattHold) { out.append("SetBatt Hold") }
        if contains(.chargeLimitReached) { out.append("Charge Limit Reached") }
        if contains(.shippingChargeLimit) { out.append("Shipping Charge Limit") }
        if unknownBits != 0 {
            out.append(String(format: "0x%08X", unknownBits))
        }
        return out
    }

    public var summary: String {
        rawValue == 0 ? "None" : labels.joined(separator: ", ")
    }
}

/// Decoded `PortControllerSrcTypes` / SMC `D<p>ST` bitmask:
/// bit 0 = USB-PD, bit 1 = BrickID, bit 2 = Type-C Rp.
public struct PortSourceTypes: OptionSet, Sendable, Hashable, Codable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let usbPD   = PortSourceTypes(rawValue: 1 << 0)
    public static let brickID = PortSourceTypes(rawValue: 1 << 1)
    public static let typeC   = PortSourceTypes(rawValue: 1 << 2)

    public var labels: [String] {
        var out: [String] = []
        if contains(.usbPD) { out.append("USB-PD") }
        if contains(.typeC) { out.append("Type-C Rp") }
        if contains(.brickID) { out.append("BrickID") }
        let unknown = rawValue & ~0x7
        if unknown != 0 { out.append(String(format: "0x%X", unknown)) }
        return out
    }
}

/// Decoded `AppleSmartBattery.ManufacturerData` (SMC `BMDA`, SMBus command `0x23`),
/// including fixed big-endian revision fields and trailing length-prefixed ASCII subfields.
public struct BatteryManufacturerData: Sendable, Codable, Equatable {
    public var packLotCode: UInt16
    public var pcbLotCode: UInt16
    public var firmwareVersion: UInt16
    public var hardwareRevision: UInt16
    public var cellRevision: UInt16
    /// Length-prefixed ASCII subfields starting at byte 12 (e.g. `["1914", "00B", "ATL"]`).
    public var subfields: [String]

    public init(packLotCode: UInt16, pcbLotCode: UInt16, firmwareVersion: UInt16,
                hardwareRevision: UInt16, cellRevision: UInt16, subfields: [String]) {
        self.packLotCode = packLotCode
        self.pcbLotCode = pcbLotCode
        self.firmwareVersion = firmwareVersion
        self.hardwareRevision = hardwareRevision
        self.cellRevision = cellRevision
        self.subfields = subfields
    }

    /// Cell vendor code from the third trailing ASCII subfield (e.g. `"ATL"`).
    public var cellVendor: String? {
        subfields.count >= 3 ? subfields[2] : nil
    }

    public var firmwareVersionHex: String { String(format: "0x%08x", UInt32(firmwareVersion)) }
    public var hardwareRevisionHex: String { String(format: "0x%04x", hardwareRevision) }
    public var cellRevisionHex: String { String(format: "0x%04x", cellRevision) }

    public static func parse(_ data: Data?) -> BatteryManufacturerData? {
        guard let data, data.count >= 10 else { return nil }
        func u16BE(_ offset: Int) -> UInt16 {
            (UInt16(data[offset]) << 8) | UInt16(data[offset + 1])
        }

        var subfields: [String] = []
        var pos = 12
        while pos < data.count {
            let length = Int(data[pos])
            guard length > 0, pos + 1 + length <= data.count else { break }
            let slice = data[(pos + 1)..<(pos + 1 + length)]
            guard slice.allSatisfy({ (0x20...0x7E).contains($0) }),
                  let text = String(bytes: slice, encoding: .ascii) else { break }
            subfields.append(text)
            pos += 1 + length
        }

        return BatteryManufacturerData(
            packLotCode: u16BE(0),
            pcbLotCode: u16BE(2),
            firmwareVersion: u16BE(4),
            hardwareRevision: u16BE(6),
            cellRevision: u16BE(8),
            subfields: subfields
        )
    }
}
