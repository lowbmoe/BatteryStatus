import Foundation

/// USB-PD Discover Identity data from an `IOPort` `SOP`, `SOP'` (`IOPortTransportComponentCCUSBPDSOPp`),
/// or `SOP''` (`IOPortTransportComponentCCUSBPDSOPpp`) component.
public struct USBPDPartnerIdentity: Sendable, Codable, Equatable {
    public var vendorID: Int?
    public var productID: Int?
    public var bcdDevice: Int?
    /// 1-based USB-PD specification revision as published by `IOPort` (e.g. `3` = PD 3.0).
    public var specRevision: Int?
    /// Kernel-decoded product type string on `SOP'`/`SOP''` components (e.g. `"Passive Cable"`).
    public var productTypeDescription: String?
    /// Little-endian 32-bit VDO words from `Metadata.VDOs`.
    public var vdos: [UInt32]

    public init(vendorID: Int? = nil, productID: Int? = nil, bcdDevice: Int? = nil,
                specRevision: Int? = nil, productTypeDescription: String? = nil, vdos: [UInt32] = []) {
        self.vendorID = vendorID
        self.productID = productID
        self.bcdDevice = bcdDevice
        self.specRevision = specRevision
        self.productTypeDescription = productTypeDescription
        self.vdos = vdos
    }

    /// Decoded ID Header VDO (`VDO[0]`), when present.
    public var identityHeader: PDIdentityHeader? {
        guard let first = vdos.first, first != 0 else { return nil }
        return USBPD.decodeIdentityHeader(first)
    }

    /// USB-IF Certification Test ID (`VDO[1]`), when non-zero.
    public var certStatXID: UInt32? {
        guard vdos.count >= 2, vdos[1] != 0 else { return nil }
        return vdos[1]
    }

    /// Decoded cable eMarker VDOs (`VDO[0]` + `VDO[3]`) for `SOP'` cable components.
    public var cableVDO: PDCableVDO? {
        guard vdos.count >= 4 else { return nil }
        return USBPD.decodeCableVDO(idHeader: vdos[0], cableVDO: vdos[3], specRevision: specRevision)
    }

    /// Parses an `IOPortTransportComponentCCUSBPDSOP`, `SOPp`, or `SOPpp` property dictionary.
    public static func parse(_ dict: [String: Any]?) -> USBPDPartnerIdentity? {
        guard let dict else { return nil }
        let meta = PV.dict(dict["Metadata"]) ?? [:]
        let vid = (PV.int(dict["Vendor ID"]) ?? PV.int(meta["Vendor ID"])).flatMap { $0 != 0 ? $0 : nil }
        let pid = (PV.int(dict["Product ID"]) ?? PV.int(meta["Product ID"])).flatMap { $0 != 0 ? $0 : nil }
        let bcd = (PV.int(meta["bcdDevice"]) ?? PV.int(dict["bcdDevice"])).flatMap { $0 != 0 ? $0 : nil }
        let rev = (PV.int(dict["Specification Revision"]) ?? PV.int(dict["SpecRevision"])).flatMap { $0 > 0 ? $0 : nil }
        let pTypeDesc = PV.string(dict["Product Type Description"]) ?? PV.string(meta["Product Type Description"])
        let vdos = (PV.array(meta["VDOs"]) ?? PV.array(dict["VDOs"]) ?? []).compactMap { item -> UInt32? in
            guard let data = PV.data(item), data.count >= 4 else { return nil }
            return UInt32(data[0])
                | (UInt32(data[1]) << 8)
                | (UInt32(data[2]) << 16)
                | (UInt32(data[3]) << 24)
        }
        guard vid != nil || pid != nil || !vdos.isEmpty || rev != nil || pTypeDesc != nil else { return nil }
        return USBPDPartnerIdentity(vendorID: vid, productID: pid, bcdDevice: bcd,
                                    specRevision: rev, productTypeDescription: pTypeDesc, vdos: vdos)
    }
}

/// Active USB device metadata read from an `IOPort`'s `USB2` / `USB3` transport child.
public struct ConnectedUSBDevice: Sendable, Codable, Equatable {
    public var productName: String?
    public var manufacturer: String?
    public var vendorID: Int?
    public var productID: Int?
    public var generationDescription: String?
    public var dataRateDescription: String?

    public init(productName: String? = nil, manufacturer: String? = nil,
                vendorID: Int? = nil, productID: Int? = nil,
                generationDescription: String? = nil, dataRateDescription: String? = nil) {
        self.productName = productName
        self.manufacturer = manufacturer
        self.vendorID = vendorID
        self.productID = productID
        self.generationDescription = generationDescription
        self.dataRateDescription = dataRateDescription
    }

    public var speedSummary: String? {
        let rate = dataRateDescription.flatMap { $0.isEmpty || $0 == "None" ? nil : $0 }
        let gen = generationDescription.flatMap { $0.isEmpty ? nil : $0 }
        switch (gen, rate) {
        case let (g?, r?): return "\(g) · \(r)"
        case let (g?, nil): return g
        case let (nil, r?): return r
        case (nil, nil): return nil
        }
    }

    public static func parse(_ dict: [String: Any]?) -> ConnectedUSBDevice? {
        guard let dict, PV.bool(dict["Active"]) == true else { return nil }
        let meta = PV.dict(dict["Metadata"]) ?? [:]
        let product = PV.string(dict["Product"]) ?? PV.string(meta["Product"])
        let mfg = PV.string(dict["Manufacturer"]) ?? PV.string(meta["Manufacturer"])
        let vid = (PV.int(dict["Vendor ID"]) ?? PV.int(meta["Vendor ID"])).flatMap { $0 != 0 ? $0 : nil }
        let pid = (PV.int(dict["Product ID"]) ?? PV.int(meta["Product ID"])).flatMap { $0 != 0 ? $0 : nil }
        let gen = PV.string(dict["GenerationDescription"])
        let rate = PV.string(dict["DataRateDescription"]).flatMap { $0 == "None" ? nil : $0 }
        guard product != nil || mfg != nil || vid != nil || rate != nil else { return nil }
        return ConnectedUSBDevice(productName: product, manufacturer: mfg, vendorID: vid, productID: pid,
                                  generationDescription: gen, dataRateDescription: rate)
    }
}

/// Physical USB-C / MagSafe port state read from the `IOPort` IORegistry hierarchy.
public struct PhysicalPortInfo: Sendable, Codable, Equatable {
    /// Parent `AppleHPMDevice` `RID` (aligns with `PortControllerInfo` ordering).
    public var rid: Int?
    /// E.g. `"USB-C"` or `"MagSafe 3"`.
    public var portType: String
    /// 1-based physical port number within `portType`.
    public var portNumber: Int
    /// Raw description, e.g. `"Port-USB-C@3"` or `"Port-MagSafe 3@1"`.
    public var portDescription: String
    public var connectionActive: Bool
    /// `1` = CC1, `2` = CC2, `0` / nil = disconnected.
    public var plugOrientation: Int?
    public var activeCable: Bool?
    public var opticalCable: Bool?
    public var overcurrentCount: Int?
    public var connectionCount: Int?
    public var plugEventCount: Int?
    public var fwVersionHex: String?
    /// Raw 32-bit little-endian port controller `Status Reg` (plug, orientation, power/data roles).
    public var statusReg: UInt32?
    /// Raw `Data Status Reg` hex string from the USB-C port controller.
    public var dataStatusRegHex: String?
    public var powerInActive: Bool?
    public var ccActive: Bool?
    public var sop: USBPDPartnerIdentity?
    public var cableSOPPrime: USBPDPartnerIdentity?
    public var cableSOPDoublePrime: USBPDPartnerIdentity?
    public var usbDevice: ConnectedUSBDevice?

    public init(rid: Int? = nil, portType: String, portNumber: Int, portDescription: String,
                connectionActive: Bool = false, plugOrientation: Int? = nil,
                activeCable: Bool? = nil, opticalCable: Bool? = nil,
                overcurrentCount: Int? = nil, connectionCount: Int? = nil, plugEventCount: Int? = nil,
                fwVersionHex: String? = nil, statusReg: UInt32? = nil, dataStatusRegHex: String? = nil,
                powerInActive: Bool? = nil, ccActive: Bool? = nil,
                sop: USBPDPartnerIdentity? = nil,
                cableSOPPrime: USBPDPartnerIdentity? = nil,
                cableSOPDoublePrime: USBPDPartnerIdentity? = nil,
                usbDevice: ConnectedUSBDevice? = nil) {
        self.rid = rid
        self.portType = portType
        self.portNumber = portNumber
        self.portDescription = portDescription
        self.connectionActive = connectionActive
        self.plugOrientation = plugOrientation
        self.activeCable = activeCable
        self.opticalCable = opticalCable
        self.overcurrentCount = overcurrentCount
        self.connectionCount = connectionCount
        self.plugEventCount = plugEventCount
        self.fwVersionHex = fwVersionHex
        self.statusReg = statusReg
        self.dataStatusRegHex = dataStatusRegHex
        self.powerInActive = powerInActive
        self.ccActive = ccActive
        self.sop = sop
        self.cableSOPPrime = cableSOPPrime
        self.cableSOPDoublePrime = cableSOPDoublePrime
        self.usbDevice = usbDevice
    }

    /// Friendly display name: `"USB-C #3"` or `"MagSafe 3"`.
    public var displayName: String {
        if portType.localizedCaseInsensitiveContains("MagSafe"), portNumber <= 1 {
            return portType
        }
        return "\(portType) #\(portNumber)"
    }

    /// `"CC1"` or `"CC2"` when plugged in.
    public var orientationText: String? {
        switch plugOrientation {
        case 1: return "CC1"
        case 2: return "CC2"
        default: return nil
        }
    }

    /// Verified `Status Reg` bit 5 (`PortRole`: `0` = Sink, `1` = Source), when plugged in.
    public var statusPortRole: String? {
        guard let reg = statusReg, (reg & 1) == 1 else { return nil }
        return ((reg >> 5) & 1) == 1 ? "Source" : "Sink"
    }

    /// Verified `Status Reg` bit 6 (`DataRole`: `0` = UFP, `1` = DFP), when plugged in.
    public var statusDataRole: String? {
        guard let reg = statusReg, (reg & 1) == 1 else { return nil }
        return ((reg >> 6) & 1) == 1 ? "DFP" : "UFP"
    }

    /// Verified `Status Reg` bit 7 (`VconnStatus`: `1` = Mac is supplying VCONN to the cable), when plugged in.
    public var statusVconnActive: Bool? {
        guard let reg = statusReg, (reg & 1) == 1 else { return nil }
        return ((reg >> 7) & 1) == 1
    }

    /// Human-readable cable summary when an eMarker (`SOP'`) or active/optical cable flag is present.
    public var cableSummary: String? {
        if let vdo = cableSOPPrime?.cableVDO { return vdo.summary }
        if let desc = cableSOPPrime?.productTypeDescription, !desc.isEmpty { return desc }
        if opticalCable == true { return "Optical Cable" }
        if activeCable == true { return "Active Cable" }
        return nil
    }

    public var statusRegHex: String? {
        statusReg.map { String(format: "0x%08X", $0) }
    }
}

public enum IOPortParser {
    /// Parses one `IOPort` node and its optional `Power In`, `CC`, `SOP`, `SOP'`, `SOP''`, and `USB` children.
    public static func parse(portProps: [String: Any], parentRID: Int? = nil,
                             powerInProps: [String: Any]? = nil, ccProps: [String: Any]? = nil,
                             sopProps: [String: Any]? = nil,
                             sopPrimeProps: [String: Any]? = nil,
                             sopDoublePrimeProps: [String: Any]? = nil,
                             usbProps: [String: Any]? = nil) -> PhysicalPortInfo? {
        let portType = PV.string(portProps["PortTypeDescription"]) ?? ""
        let features = (PV.array(portProps["FeaturesSupported"]) ?? []).compactMap { PV.string($0) }
        let isPowerPort = features.contains("Power In")
            || portType == "USB-C"
            || portType.localizedCaseInsensitiveContains("MagSafe")
        guard isPowerPort else { return nil }

        let number = PV.int(portProps["PortNumber"]) ?? 0
        let desc = PV.string(portProps["PortDescription"]) ?? PV.string(portProps["Description"]) ?? "\(portType)@\(number)"
        let orient = PV.int(portProps["PlugOrientation"]).flatMap { $0 > 0 ? $0 : nil }

        var fwHex: String?
        if let fwData = PV.data(portProps["FW Version"]), fwData.count >= 4 {
            let word = UInt32(fwData[0])
                | (UInt32(fwData[1]) << 8)
                | (UInt32(fwData[2]) << 16)
                | (UInt32(fwData[3]) << 24)
            fwHex = String(format: "0x%08X", word)
        }

        var statusReg: UInt32?
        if let sData = PV.data(portProps["Status Reg"]), sData.count >= 4 {
            statusReg = UInt32(sData[0])
                | (UInt32(sData[1]) << 8)
                | (UInt32(sData[2]) << 16)
                | (UInt32(sData[3]) << 24)
        }

        var dataStatusHex: String?
        if let dsData = PV.data(portProps["Data Status Reg"]), !dsData.isEmpty {
            dataStatusHex = "0x" + dsData.reversed().map { String(format: "%02X", $0) }.joined()
        }

        var sop = USBPDPartnerIdentity.parse(sopProps)
        if sop == nil, let ccProps {
            let vid = PV.int(ccProps["Vendor ID (SOP)"]).flatMap { $0 != 0 ? $0 : nil }
            let pid = PV.int(ccProps["Product ID (SOP)"]).flatMap { $0 != 0 ? $0 : nil }
            if vid != nil || pid != nil {
                sop = USBPDPartnerIdentity(vendorID: vid, productID: pid)
            }
        }

        var cableSOPPrime = USBPDPartnerIdentity.parse(sopPrimeProps)
        if cableSOPPrime == nil, let ccProps {
            let vid = PV.int(ccProps["Vendor ID (SOP1)"]).flatMap { $0 != 0 ? $0 : nil }
            let pid = PV.int(ccProps["Product ID (SOP1)"]).flatMap { $0 != 0 ? $0 : nil }
            if vid != nil || pid != nil {
                cableSOPPrime = USBPDPartnerIdentity(vendorID: vid, productID: pid)
            }
        }
        let cableSOPDoublePrime = USBPDPartnerIdentity.parse(sopDoublePrimeProps)
        let usbDevice = ConnectedUSBDevice.parse(usbProps)

        return PhysicalPortInfo(
            rid: parentRID,
            portType: portType.isEmpty ? "Port" : portType,
            portNumber: number,
            portDescription: desc,
            connectionActive: PV.bool(portProps["ConnectionActive"]) ?? false,
            plugOrientation: orient,
            activeCable: PV.bool(portProps["ActiveCable"]),
            opticalCable: PV.bool(portProps["OpticalCable"]),
            overcurrentCount: PV.int(portProps["Overcurrent Count"]),
            connectionCount: PV.int(portProps["ConnectionCount"]),
            plugEventCount: PV.int(portProps["Plug Event Count"]),
            fwVersionHex: fwHex,
            statusReg: statusReg,
            dataStatusRegHex: dataStatusHex,
            powerInActive: powerInProps.flatMap { PV.bool($0["Active"]) },
            ccActive: ccProps.flatMap { PV.bool($0["Active"]) },
            sop: sop,
            cableSOPPrime: cableSOPPrime,
            cableSOPDoublePrime: cableSOPDoublePrime,
            usbDevice: usbDevice)
    }
}
