import Foundation

/// A USB Power Delivery source capability (Power Data Object).
public enum PDObject: Sendable, Equatable, Codable {
    case fixed(voltageMV: Int, maxCurrentMA: Int)
    case variable(minVoltageMV: Int, maxVoltageMV: Int, maxCurrentMA: Int)
    case battery(minVoltageMV: Int, maxVoltageMV: Int, maxPowerMW: Int)
    /// SPR Programmable Power Supply (augmented PDO).
    case pps(minVoltageMV: Int, maxVoltageMV: Int, maxCurrentMA: Int, powerLimited: Bool)
    /// EPR Adjustable Voltage Supply; `pdpW` is the PD power rating in watts.
    case eprAVS(minVoltageMV: Int, maxVoltageMV: Int, pdpW: Int)
    /// SPR Adjustable Voltage Supply: max current at 15 V and at 20 V.
    case sprAVS(maxCurrent15VMA: Int, maxCurrent20VMA: Int)
    case unknown(raw: UInt32)

    /// Highest power this object can deliver, in milliwatts.
    public var maxPowerMW: Int? {
        switch self {
        case let .fixed(v, i): return v * i / 1000
        case let .variable(_, maxV, i): return maxV * i / 1000
        case let .battery(_, _, p): return p
        case let .pps(_, maxV, i, _): return maxV * i / 1000
        case let .eprAVS(_, _, pdp): return pdp * 1000
        case let .sprAVS(i15, i20): return max(15 * i15, 20 * i20)
        case .unknown: return nil
        }
    }

    public var kindName: String {
        switch self {
        case .fixed: return "Fixed"
        case .variable: return "Variable"
        case .battery: return "Battery"
        case .pps: return "PPS"
        case .eprAVS: return "EPR AVS"
        case .sprAVS: return "SPR AVS"
        case .unknown: return "Unknown"
        }
    }

    /// Short human description, e.g. "20V 5A" or "PPS 3.3–21V 5A".
    public var summary: String {
        func v(_ mv: Int) -> String { Format.compactVolts(mv) }
        func range(_ lo: Int, _ hi: Int) -> String { Format.compactVoltRange(lo, hi) }
        func a(_ ma: Int) -> String { Format.compactAmps(ma) }
        switch self {
        case let .fixed(mv, ma): return "\(v(mv)) \(a(ma))"
        case let .variable(lo, hi, ma): return "\(range(lo, hi)) \(a(ma))"
        case let .battery(lo, hi, mw): return "\(range(lo, hi)) \(mw / 1000)W"
        case let .pps(lo, hi, ma, _): return "PPS \(range(lo, hi)) \(a(ma))"
        case let .eprAVS(lo, hi, pdp): return "AVS \(range(lo, hi)) \(pdp)W"
        case let .sprAVS(i15, i20): return "AVS 15V \(a(i15)) / 20V \(a(i20))"
        case let .unknown(raw): return String(format: "0x%08X", raw)
        }
    }
}

/// The negotiated contract (Request Data Object decoded against the source's PDO list).
public struct PDContract: Sendable, Equatable, Codable {
    /// 1-based position of the selected PDO.
    public var objectPosition: Int
    public var pdo: PDObject?
    public var voltageMV: Int?
    public var operatingCurrentMA: Int?
    public var maxCurrentMA: Int?
    public var operatingPowerMW: Int?

    public init(objectPosition: Int, pdo: PDObject?, voltageMV: Int?, operatingCurrentMA: Int?, maxCurrentMA: Int?, operatingPowerMW: Int?) {
        self.objectPosition = objectPosition
        self.pdo = pdo
        self.voltageMV = voltageMV
        self.operatingCurrentMA = operatingCurrentMA
        self.maxCurrentMA = maxCurrentMA
        self.operatingPowerMW = operatingPowerMW
    }
}

/// Source capability flags carried in Fixed Supply PDO #1 (bits 29..23, USB-PD 3.0/3.1).
public struct PDSourceFlags: Sendable, Equatable, Codable {
    public var dualRolePower: Bool
    public var usbSuspendSupported: Bool
    public var unconstrainedPower: Bool
    public var usbCommunicationsCapable: Bool
    public var dualRoleData: Bool
    public var unchunkedExtendedMessages: Bool
    public var eprModeCapable: Bool

    public init(dualRolePower: Bool, usbSuspendSupported: Bool, unconstrainedPower: Bool,
                usbCommunicationsCapable: Bool, dualRoleData: Bool,
                unchunkedExtendedMessages: Bool, eprModeCapable: Bool) {
        self.dualRolePower = dualRolePower
        self.usbSuspendSupported = usbSuspendSupported
        self.unconstrainedPower = unconstrainedPower
        self.usbCommunicationsCapable = usbCommunicationsCapable
        self.dualRoleData = dualRoleData
        self.unchunkedExtendedMessages = unchunkedExtendedMessages
        self.eprModeCapable = eprModeCapable
    }

    public var labels: [String] {
        var out: [String] = []
        if unconstrainedPower { out.append("Unconstrained Power") }
        if eprModeCapable { out.append("EPR Capable") }
        if dualRolePower { out.append("Dual-Role Power") }
        if usbCommunicationsCapable { out.append("USB Data") }
        if dualRoleData { out.append("Dual-Role Data") }
        if unchunkedExtendedMessages { out.append("Unchunked Ext.") }
        if usbSuspendSupported { out.append("USB Suspend") }
        return out
    }
}

/// Decoded USB-PD Discover Identity Header VDO (VDO[0], USB-PD 3.0/3.1 Table 6-29).
public struct PDIdentityHeader: Sendable, Equatable, Codable {
    public var usbHostCapable: Bool
    public var usbDeviceCapable: Bool
    public var ufpProductType: Int
    public var modalOperation: Bool
    public var dfpProductType: Int
    public var connectorType: Int
    public var vendorID: Int

    public init(usbHostCapable: Bool, usbDeviceCapable: Bool, ufpProductType: Int,
                modalOperation: Bool, dfpProductType: Int, connectorType: Int, vendorID: Int) {
        self.usbHostCapable = usbHostCapable
        self.usbDeviceCapable = usbDeviceCapable
        self.ufpProductType = ufpProductType
        self.modalOperation = modalOperation
        self.dfpProductType = dfpProductType
        self.connectorType = connectorType
        self.vendorID = vendorID
    }

    public var productTypeName: String? {
        switch dfpProductType {
        case 1: return "PDUSB Hub"
        case 2: return "PDUSB Host"
        case 3: return "Power Brick"
        default: break
        }
        switch ufpProductType {
        case 1: return "PDUSB Hub"
        case 2: return "PDUSB Peripheral"
        case 3: return "PSD"
        case 5: return "Alternate Mode Adapter"
        default: return nil
        }
    }

    public var connectorTypeName: String? {
        switch connectorType {
        case 2: return "USB-C Receptacle"
        case 3: return "USB-C Plug"
        default: return nil
        }
    }
}

/// Decoded USB-PD Cable eMarker VDO (Passive Cable VDO Table 6-42 / Active Cable VDO 1 Table 6-43).
public struct PDCableVDO: Sendable, Equatable, Codable {
    public var isActive: Bool
    public var maxCurrentA: Int?
    /// Maximum VBUS voltage handling rating (20, 30, 40, or 50 V).
    public var maxVoltageV: Int?
    public var eprCapable: Bool
    public var usbSpeed: String?
    /// Approximate cable length decoded from Cable Latency bits [16:13] (e.g. `"~1 m"`, `"~2 m"`).
    public var latencyText: String?
    /// `true` for Passive cables; bit 4 (`VBUS Through Cable`) for Active cables.
    public var vbusThroughCable: Bool
    /// Bit 3 on Active Cable VDO 1 (`SOP''` controller present at far end).
    public var sopDoublePrimePresent: Bool
    /// Plug connector type from bits [19:18] (`"USB-C"` or `"Captive"`).
    public var connectorType: String?
    public var hwVersion: Int
    public var fwVersion: Int

    public init(isActive: Bool, maxCurrentA: Int?, maxVoltageV: Int?, eprCapable: Bool,
                usbSpeed: String?, latencyText: String? = nil, vbusThroughCable: Bool = true,
                sopDoublePrimePresent: Bool = false, connectorType: String? = nil,
                hwVersion: Int = 0, fwVersion: Int = 0) {
        self.isActive = isActive
        self.maxCurrentA = maxCurrentA
        self.maxVoltageV = maxVoltageV
        self.eprCapable = eprCapable
        self.usbSpeed = usbSpeed
        self.latencyText = latencyText
        self.vbusThroughCable = vbusThroughCable
        self.sopDoublePrimePresent = sopDoublePrimePresent
        self.connectorType = connectorType
        self.hwVersion = hwVersion
        self.fwVersion = fwVersion
    }

    /// Maximum nominal USB-PD power the cable is rated to carry, in watts.
    /// Uses USB-PD 3.1 nominal voltages (20 V → 20×I, 30 V → 28×I, 40 V → 36×I, 50 V → 48×I).
    public var maxPowerW: Int? {
        guard vbusThroughCable, let a = maxCurrentA else { return nil }
        if eprCapable && (maxVoltageV == nil || maxVoltageV == 50) { return 48 * a }
        guard let v = maxVoltageV else { return nil }
        let nominalV: Int = switch v {
        case 30: 28
        case 40: 36
        case 50: 48
        default: v
        }
        return nominalV * a
    }

    /// Short badge for tight single-line layouts (menu bar popover), e.g. `"240W EPR · 40G"`.
    public var badgeSummary: String {
        var parts: [String] = []
        if !vbusThroughCable {
            parts.append("No VBUS")
        } else if let w = maxPowerW {
            parts.append(eprCapable ? "\(w)W EPR" : "\(w)W")
        } else if let a = maxCurrentA {
            parts.append("\(a)A")
        }
        if let usbSpeed {
            let shortSpeed: String = if usbSpeed.contains("80 Gbps") {
                "80G"
            } else if usbSpeed.contains("40 Gbps") {
                "40G"
            } else if usbSpeed.contains("10–20 Gbps") {
                "20G"
            } else if usbSpeed.contains("10 Gbps") {
                "10G"
            } else if usbSpeed.contains("5 Gbps") {
                "5G"
            } else {
                usbSpeed
            }
            parts.append(shortSpeed)
        }
        return parts.isEmpty ? (isActive ? "Active" : "Passive") : parts.joined(separator: " · ")
    }

    /// Compact summary for tables, e.g. `"5A · 240W EPR · 40 Gbps"` or `"3A · 60W · USB 2.0"`.
    public var compactSummary: String {
        var parts: [String] = []
        if !vbusThroughCable {
            parts.append("No VBUS")
        } else {
            if let a = maxCurrentA { parts.append("\(a)A") }
            if let w = maxPowerW {
                parts.append(eprCapable ? "\(w)W EPR" : "\(w)W")
            } else if eprCapable {
                parts.append("EPR")
            }
        }
        if let usbSpeed { parts.append(usbSpeed) }
        return parts.isEmpty ? (isActive ? "Active" : "Passive") : parts.joined(separator: " · ")
    }

    /// Full human-readable summary, e.g. `"Passive · 5A · 50V (240W EPR) · USB4 Gen 3 (40 Gbps) · ~1 m"`.
    public var summary: String {
        var parts: [String] = [isActive ? "Active" : "Passive"]
        if !vbusThroughCable {
            parts.append("No VBUS")
        } else {
            if let a = maxCurrentA { parts.append("\(a)A") }
            if let v = maxVoltageV {
                if let w = maxPowerW {
                    parts.append(eprCapable ? "\(v)V (\(w)W EPR)" : "\(v)V (\(w)W)")
                } else {
                    parts.append("\(v)V")
                }
            } else if eprCapable {
                parts.append("EPR 240W")
            }
        }
        if let usbSpeed { parts.append(usbSpeed) }
        if let latencyText { parts.append(latencyText) }
        return parts.joined(separator: " · ")
    }
}

public enum USBPD {
    /// Decodes capability flags from the first Fixed Supply PDO (raw word 0).
    /// Returns nil when the word is zero or not a Fixed Supply PDO.
    public static func decodeSourceFlags(_ raw: UInt32) -> PDSourceFlags? {
        guard raw != 0, (raw >> 30) == 0 else { return nil }
        return PDSourceFlags(
            dualRolePower: (raw >> 29) & 1 == 1,
            usbSuspendSupported: (raw >> 28) & 1 == 1,
            unconstrainedPower: (raw >> 27) & 1 == 1,
            usbCommunicationsCapable: (raw >> 26) & 1 == 1,
            dualRoleData: (raw >> 25) & 1 == 1,
            unchunkedExtendedMessages: (raw >> 24) & 1 == 1,
            eprModeCapable: (raw >> 23) & 1 == 1)
    }

    /// Decodes the USB-PD Discover Identity Header VDO (VDO[0]).
    public static func decodeIdentityHeader(_ raw: UInt32) -> PDIdentityHeader {
        PDIdentityHeader(
            usbHostCapable: (raw >> 31) & 1 == 1,
            usbDeviceCapable: (raw >> 30) & 1 == 1,
            ufpProductType: Int((raw >> 27) & 0x7),
            modalOperation: (raw >> 26) & 1 == 1,
            dfpProductType: Int((raw >> 23) & 0x7),
            connectorType: Int((raw >> 21) & 0x3),
            vendorID: Int(raw & 0xFFFF))
    }

    /// Decodes USB-PD `SOP'` cable eMarker VDOs (`VDO[0]` ID Header + `VDO[3]` Passive Cable VDO /
    /// Active Cable VDO 1, per USB-PD 3.0/3.1/3.2 Tables 6-42 and 6-43).
    /// `specRevision` is the 1-based IOPort revision (`2` = PD 2.0, `3` = PD 3.0/3.1), when available.
    public static func decodeCableVDO(idHeader: UInt32, cableVDO: UInt32, specRevision: Int? = nil) -> PDCableVDO? {
        let ufpType = Int((idHeader >> 27) & 0x7)
        guard ufpType == 3 || ufpType == 4 else { return nil }
        let isActive = ufpType == 4
        let isPD2 = specRevision == 2

        let hwVersion = Int((cableVDO >> 28) & 0xF)
        let fwVersion = Int((cableVDO >> 24) & 0xF)
        let connCode = Int((cableVDO >> 18) & 0x3)
        let connectorType: String? = switch connCode {
        case 2: "USB-C"
        case 3: "Captive"
        default: nil
        }

        let latencyCode = Int((cableVDO >> 13) & 0xF)
        let latencyText: String? = switch latencyCode {
        case 1: "~1 m"
        case 2: "~2 m"
        case 3: "~3 m"
        case 4: "~4 m"
        case 5: "~5 m"
        case 6: "~6 m"
        case 7: "~7 m"
        case 8: isActive ? "~100 m" : ">7 m"
        case 9 where isActive: "~200 m"
        case 10 where isActive: "~300 m"
        default: nil
        }

        let vbusThroughCable = isActive ? (((cableVDO >> 4) & 1) == 1) : true
        let sopDoublePrimePresent = isActive && (((cableVDO >> 3) & 1) == 1)

        let currentCode = Int((cableVDO >> 5) & 0x3)
        let maxCurrentA: Int? = if !vbusThroughCable {
            nil
        } else {
            switch currentCode {
            case 1: 3
            case 2: 5
            default: nil
            }
        }

        // PD 2.0 used bits [10:9] for SSTX directionality (all PD 2.0 cables are 20 V max).
        // PD 3.0/3.1/3.2 Table 6-42/6-43 encodes Maximum VBUS Voltage in bits [10:9].
        let maxVoltageV: Int? = if !vbusThroughCable {
            nil
        } else if isPD2 {
            20
        } else {
            switch Int((cableVDO >> 9) & 0x3) {
            case 0: 20
            case 1: 30
            case 2: 40
            case 3: 50
            default: nil
            }
        }

        // PD 3.1 EPR cables advertise Maximum VBUS Voltage = 50 V (bits [10:9] == 11b) and/or bit 17.
        let eprBit17 = !isPD2 && (((cableVDO >> 17) & 1) == 1)
        let eprCapable = vbusThroughCable && (eprBit17 || maxVoltageV == 50)

        let speedCode = Int(cableVDO & 0x7)
        let usbSpeed: String? = switch speedCode {
        case 0: "USB 2.0"
        case 1: isPD2 ? "USB 3.1 Gen 1 (5 Gbps)" : "USB 3.2 Gen 1 (5 Gbps)"
        case 2: isPD2 ? "USB 3.1 Gen 2 (10 Gbps)" : "USB 3.2 / USB4 Gen 2 (10–20 Gbps)"
        case 3: "USB4 Gen 3 (40 Gbps)"
        case 4: "USB4 Gen 4 (80 Gbps)"
        default: nil
        }

        return PDCableVDO(
            isActive: isActive,
            maxCurrentA: maxCurrentA,
            maxVoltageV: maxVoltageV,
            eprCapable: eprCapable,
            usbSpeed: usbSpeed,
            latencyText: latencyText,
            vbusThroughCable: vbusThroughCable,
            sopDoublePrimePresent: sopDoublePrimePresent,
            connectorType: connectorType,
            hwVersion: hwVersion,
            fwVersion: fwVersion)
    }

    /// Decodes one source PDO. Returns nil for an empty (zero) slot.
    public static func decodePDO(_ raw: UInt32) -> PDObject? {
        guard raw != 0 else { return nil }
        switch raw >> 30 {
        case 0:
            return .fixed(voltageMV: Int((raw >> 10) & 0x3FF) * 50, maxCurrentMA: Int(raw & 0x3FF) * 10)
        case 1:
            return .battery(minVoltageMV: Int((raw >> 10) & 0x3FF) * 50,
                            maxVoltageMV: Int((raw >> 20) & 0x3FF) * 50,
                            maxPowerMW: Int(raw & 0x3FF) * 250)
        case 2:
            return .variable(minVoltageMV: Int((raw >> 10) & 0x3FF) * 50,
                             maxVoltageMV: Int((raw >> 20) & 0x3FF) * 50,
                             maxCurrentMA: Int(raw & 0x3FF) * 10)
        default:
            switch (raw >> 28) & 0x3 {
            case 0:
                return .pps(minVoltageMV: Int((raw >> 8) & 0xFF) * 100,
                            maxVoltageMV: Int((raw >> 17) & 0xFF) * 100,
                            maxCurrentMA: Int(raw & 0x7F) * 50,
                            powerLimited: (raw >> 27) & 1 == 1)
            case 1:
                return .eprAVS(minVoltageMV: Int((raw >> 8) & 0xFF) * 100,
                               maxVoltageMV: Int((raw >> 17) & 0x1FF) * 100,
                               pdpW: Int(raw & 0xFF))
            case 2:
                return .sprAVS(maxCurrent15VMA: Int((raw >> 10) & 0x3FF) * 10,
                               maxCurrent20VMA: Int(raw & 0x3FF) * 10)
            default:
                return .unknown(raw: raw)
            }
        }
    }

    /// Decodes a fixed-slot list of raw PDOs (13 slots in `PortControllerPortPDO`:
    /// 0..6 SPR positions 1–7, 7..12 EPR positions 8–13), preserving empty (`0`) slots
    /// so `objectPosition` indexing stays aligned on EPR chargers with fewer than 7 SPR PDOs.
    public static func decodePDOSlots(_ raws: [Int]) -> [PDObject?] {
        raws.map { decodePDO(UInt32(truncatingIfNeeded: $0)) }
    }

    /// Decodes all non-empty PDOs across all slots (including EPR slots after zero SPR padding).
    public static func decodePDOs(_ raws: [Int]) -> [PDObject] {
        decodePDOSlots(raws).compactMap { $0 }
    }

    /// Decodes a Request Data Object against a sparse slot array (preserving 1-based positions).
    public static func decodeRDO(_ raw: UInt32, slots: [PDObject?]) -> PDContract? {
        guard raw != 0 else { return nil }
        let position = Int((raw >> 28) & 0xF)
        guard position >= 1 else { return nil }
        let pdo = position <= slots.count ? slots[position - 1] : nil
        switch pdo {
        case let .fixed(mv, _)?:
            let op = Int((raw >> 10) & 0x3FF) * 10
            let mx = Int(raw & 0x3FF) * 10
            return PDContract(objectPosition: position, pdo: pdo, voltageMV: mv,
                              operatingCurrentMA: op, maxCurrentMA: mx, operatingPowerMW: mv * op / 1000)
        case .variable?:
            let op = Int((raw >> 10) & 0x3FF) * 10
            let mx = Int(raw & 0x3FF) * 10
            return PDContract(objectPosition: position, pdo: pdo, voltageMV: nil,
                              operatingCurrentMA: op, maxCurrentMA: mx, operatingPowerMW: nil)
        case .battery?:
            let op = Int((raw >> 10) & 0x3FF) * 250
            return PDContract(objectPosition: position, pdo: pdo, voltageMV: nil,
                              operatingCurrentMA: nil, maxCurrentMA: nil, operatingPowerMW: op)
        case .pps?:
            let mv = Int((raw >> 9) & 0xFFF) * 20
            let op = Int(raw & 0x7F) * 50
            return PDContract(objectPosition: position, pdo: pdo, voltageMV: mv,
                              operatingCurrentMA: op, maxCurrentMA: nil, operatingPowerMW: mv * op / 1000)
        case .eprAVS?, .sprAVS?:
            // USB-PD 3.1 AVS RDO: Output Voltage in bits [20:9] is in 25 mV units (2 LSBs zero → 100 mV step).
            let mv = Int((raw >> 9) & 0xFFF) * 25
            let op = Int(raw & 0x7F) * 50
            return PDContract(objectPosition: position, pdo: pdo, voltageMV: mv,
                              operatingCurrentMA: op, maxCurrentMA: nil, operatingPowerMW: mv * op / 1000)
        case .unknown?, nil:
            return PDContract(objectPosition: position, pdo: pdo, voltageMV: nil,
                              operatingCurrentMA: nil, maxCurrentMA: nil, operatingPowerMW: nil)
        }
    }

    /// Decodes a Request Data Object against a compact list of source capabilities.
    public static func decodeRDO(_ raw: UInt32, pdos: [PDObject]) -> PDContract? {
        decodeRDO(raw, slots: pdos.map(Optional.some))
    }
}
