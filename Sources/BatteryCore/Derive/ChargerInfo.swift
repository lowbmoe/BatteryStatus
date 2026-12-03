import Foundation

/// Combined summary of one physical USB-C / MagSafe port for the Charger ports overview.
public struct PortSummary: Sendable, Codable, Equatable, Identifiable {
    public var id: Int { controllerIndex }
    public var controllerIndex: Int
    public var name: String
    public var isActivePower: Bool
    public var isConnected: Bool
    public var maxPowerMW: Int?
    public var orientationText: String?
    public var vendorID: Int?
    public var productID: Int?
    public var connectionCount: Int?
    public var attachCount: Int?
    public var overcurrentCount: Int?

    public init(controllerIndex: Int, name: String, isActivePower: Bool, isConnected: Bool,
                maxPowerMW: Int? = nil, orientationText: String? = nil,
                vendorID: Int? = nil, productID: Int? = nil,
                connectionCount: Int? = nil, attachCount: Int? = nil, overcurrentCount: Int? = nil) {
        self.controllerIndex = controllerIndex
        self.name = name
        self.isActivePower = isActivePower
        self.isConnected = isConnected
        self.maxPowerMW = maxPowerMW
        self.orientationText = orientationText
        self.vendorID = vendorID
        self.productID = productID
        self.connectionCount = connectionCount
        self.attachCount = attachCount
        self.overcurrentCount = overcurrentCount
    }

    public var vendorName: String? { vendorID.flatMap(USBVendor.name) }
}

/// Everything known about the connected charger, merged from several sources.
public struct ChargerInfo: Sendable, Codable, Equatable {
    public var connected: Bool
    public var name: String?
    public var manufacturer: String?
    public var model: String?
    public var serial: String?
    public var firmwareVersion: String?
    public var hardwareVersion: String?
    public var adapterDescription: String?
    public var adapterID: Int?
    public var adapterPowerTier: Int?
    public var ratedW: Int?
    public var voltageMV: Int?
    public var currentMA: Int?
    public var familyCode: Int?
    public var isWireless: Bool?
    /// Source capabilities (USB-PD PDOs, or the adapter's HVC menu as fixed PDOs).
    public var profiles: [PDObject] = []
    /// 1-based USB-PD object positions matching `profiles` (1–7 SPR, 8–13 EPR).
    public var profilePositions: [Int] = []
    /// 0-based index into `profiles` of the active profile.
    public var activeProfileIndex: Int?
    public var contract: PDContract?
    /// Raw 32-bit `PortControllerActiveContractRdo` when non-zero.
    public var rawContractRDO: UInt32?
    public var portIndex: Int?
    /// Friendly physical port name from `IOPort` (e.g. `"USB-C #3"`, `"MagSafe 3"`).
    public var portName: String?
    /// `1` = CC1, `2` = CC2.
    public var plugOrientation: Int?
    public var activeCable: Bool?
    public var opticalCable: Bool?
    public var cableIdentity: PDCableVDO?
    public var cableProductType: String?
    public var cableVendorID: Int?
    public var cableProductID: Int?
    public var statusPortRole: String?
    public var statusDataRole: String?
    public var statusRegHex: String?
    public var dataStatusRegHex: String?
    public var srcTypes: Int?
    public var typeCRpCurrentMA: Int?
    public var brickIDCurrentMA: Int?
    public var vendorID: Int?
    public var productID: Int?
    public var bcdDevice: Int?
    public var certStatXID: UInt32?
    /// USB-PD wire Spec Revision (`0` = 1.0, `1` = 2.0, `2` = 3.0, `3` = 3.1).
    public var pdSpecRevision: Int?
    public var sourceFlags: PDSourceFlags?
    public var partnerIdentity: PDIdentityHeader?
    public var dualRolePower: Bool?
    public var externallyPowered: Bool?
    public var portPowerRole: Int?
    public var partnerBatterySoC: Int?
    public var partnerBatteryRemainingMAh: Int?
    public var partnerBatteryDesignMAh: Int?
    public var portMaxPowerMW: Int?
    public var sprPDOCount: Int?
    public var eprPDOCount: Int?
    public var capabilityMismatch: Bool?
    public var fetStatus: Int?
    public var pdState: Int?
    public var controllerFWVersion: Int?
    public var electionFailReason: Int?
    public var portAttachCount: Int?
    public var portDetachCount: Int?
    public var portConnectionCount: Int?
    public var portPlugEventCount: Int?
    public var portHardResetCount: Int?
    public var portI2CErrorCount: Int?
    public var portOvercurrentCount: Int?
    public var portShortDetectCount: Int?
    public var portPowerRoleSwaps: Int?
    public var portDataRoleSwaps: Int?
    public var powerDistribution: PowerDistributionInfo?
    public var chargerController: ChargerControllerInfo?
    /// Rolling average DC-DC/adapter efficiency loss from `PowerTelemetryData.AdapterEfficiencyLoss` (W).
    public var telemetryEfficiencyLossW: Double?
    /// Number of simultaneously connected power adapters reported in `AppleRawAdapterDetails`.
    public var connectedAdapterCount: Int = 0
    /// Status overview of every physical USB-C / MagSafe port on the machine.
    public var allPorts: [PortSummary] = []

    public init(connected: Bool) {
        self.connected = connected
    }

    public static let disconnected = ChargerInfo(connected: false)

    /// Best guess at what the charger can deliver: the rated wattage, else the largest fixed
    /// profile (PPS ranges are often "power limited" below voltage × current), else any profile.
    public var capabilityW: Int? {
        if let ratedW { return ratedW }
        let fixed = profiles.compactMap { pdo -> Int? in
            if case .fixed = pdo { return pdo.maxPowerMW }
            return nil
        }
        let best = fixed.max() ?? profiles.compactMap(\.maxPowerMW).max()
        return best.map { $0 / 1000 }
    }

    /// Negotiated contract voltage in volts (from USB-PD contract or `AdapterDetails.AdapterVoltage`).
    public var negotiatedVoltageV: Double? {
        guard let mv = contract?.voltageMV ?? voltageMV, mv > 0 else { return nil }
        return Double(mv) / 1000
    }

    /// Difference between live measured DC-in voltage and negotiated voltage (`liveV − negotiatedV`, negative = drop).
    public func voltageDropV(liveV: Double?) -> Double? {
        guard let neg = negotiatedVoltageV, let liveV, liveV > 1 else { return nil }
        return liveV - neg
    }

    /// 1-based USB-PD slot position for `profiles[index]`.
    public func profilePosition(at index: Int) -> Int {
        index < profilePositions.count ? profilePositions[index] : index + 1
    }

    public var vendorName: String? { vendorID.flatMap(USBVendor.name) }

    public var familyName: String? { familyCode.flatMap(AdapterFamilyCode.name) }

    public var orientationText: String? {
        switch plugOrientation {
        case 1: return "CC1"
        case 2: return "CC2"
        default: return nil
        }
    }

    public var cableSummary: String? {
        if let cableIdentity { return cableIdentity.summary }
        if let cableProductType { return cableProductType }
        if opticalCable == true { return "Optical Cable" }
        if activeCable == true { return "Active Cable" }
        if activeCable == false { return "Passive Copper" }
        return nil
    }

    public var cableVendorName: String? { cableVendorID.flatMap(USBVendor.name) }

    /// Decoded `PortControllerSrcTypes` (`D<p>ST`) with optional `D<p>Rp` / `D<p>BI` current labels.
    public var detectedSourceModesText: String? {
        guard let srcTypes, srcTypes != 0 else { return nil }
        let flags = PortSourceTypes(rawValue: srcTypes)
        var parts: [String] = []
        if flags.contains(.usbPD) { parts.append("USB-PD") }
        if flags.contains(.typeC) {
            if let rp = typeCRpCurrentMA {
                parts.append("Type-C Rp (\(Format.compactAmps(rp)))")
            } else {
                parts.append("Type-C Rp")
            }
        }
        if flags.contains(.brickID) {
            if let bi = brickIDCurrentMA {
                parts.append("BrickID (\(Format.compactAmps(bi)))")
            } else {
                parts.append("BrickID")
            }
        }
        let unknown = srcTypes & ~0x7
        if unknown != 0 { parts.append(String(format: "0x%X", unknown)) }
        return parts.joined(separator: " · ")
    }
}

public enum USBVendor {
    /// Verified official USB-IF vendor IDs for common charger, dock, display, and PD-controller makers.
    public static func name(_ id: Int) -> String? {
        switch id {
        case 0x03F0: return "HP"
        case 0x0424: return "Microchip"
        case 0x043E: return "LG"
        case 0x0451: return "Texas Instruments"
        case 0x045E: return "Microsoft"
        case 0x0483: return "STMicroelectronics"
        case 0x04B4: return "Infineon"
        case 0x04E8: return "Samsung"
        case 0x0502: return "Acer"
        case 0x050D: return "Belkin"
        case 0x054C: return "Sony"
        case 0x05AC: return "Apple"
        case 0x05E3: return "Genesys Logic"
        case 0x0B05: return "ASUS"
        case 0x0BDA: return "Realtek"
        case 0x12D1: return "Huawei"
        case 0x1532: return "Razer"
        case 0x17E9: return "DisplayLink"
        case 0x17EF: return "Lenovo"
        case 0x18D1: return "Google"
        case 0x1FC9: return "NXP"
        case 0x2109: return "VIA Labs"
        case 0x2188: return "CalDigit"
        case 0x2717: return "Xiaomi"
        case 0x291A: return "Anker"
        case 0x32AC: return "Framework"
        case 0x413C: return "Dell"
        default: return nil
        }
    }
}

public enum ChargerResolver {
    /// Merges charger data. Precedence: IOPS adapter details → registry `AdapterDetails`
    /// → system_profiler → decoded USB-PD & `IOPort` data. Nothing is reported while disconnected,
    /// because the port controller keeps the last contract after unplugging.
    public static func resolve(connected: Bool, iops: AdapterDetails?, battery: BatteryInfo?,
                               apple: AppleReport?, ioPorts: [PhysicalPortInfo] = [],
                               portOptions: PortSMCOptions? = nil) -> ChargerInfo {
        guard connected else { return .disconnected }
        var c = ChargerInfo(connected: true)
        let reg = battery?.adapter
        let sp = apple?.charger

        c.name = iops?.name ?? reg?.name ?? sp?.name
        c.manufacturer = iops?.manufacturer ?? reg?.manufacturer ?? sp?.manufacturer
        c.model = iops?.model ?? reg?.model
        c.serial = iops?.serial ?? reg?.serial ?? sp?.serial
        c.firmwareVersion = iops?.firmwareVersion ?? reg?.firmwareVersion ?? sp?.firmwareVersion
        c.hardwareVersion = iops?.hardwareVersion ?? reg?.hardwareVersion ?? sp?.hardwareVersion
        c.adapterDescription = iops?.adapterDescription ?? reg?.adapterDescription
        c.adapterID = iops?.adapterID ?? reg?.adapterID
        c.adapterPowerTier = iops?.adapterPowerTier ?? reg?.adapterPowerTier
        c.ratedW = iops?.watts ?? reg?.watts ?? sp?.watts
        c.voltageMV = iops?.voltageMV ?? reg?.voltageMV
        c.currentMA = iops?.currentMA ?? reg?.currentMA
        c.familyCode = iops?.familyCode ?? reg?.familyCode
        c.isWireless = iops?.isWireless ?? reg?.isWireless
        c.powerDistribution = battery?.powerDistribution
        c.chargerController = battery?.chargerController
        c.telemetryEfficiencyLossW = battery?.telemetry?.adapterEfficiencyLossW
        c.connectedAdapterCount = max(battery?.allAdapters.count ?? 0, 1)

        let ports = battery?.ports ?? []
        let fedList = battery?.fed ?? []

        if let port = activePort(ports) {
            c.portIndex = port.index
            let slots = port.pdoSlots
            var profiles: [PDObject] = []
            var positions: [Int] = []
            for (slotIdx, pdo) in slots.enumerated() {
                if let pdo {
                    profiles.append(pdo)
                    positions.append(slotIdx + 1)
                }
            }
            c.profiles = profiles
            c.profilePositions = positions
            c.contract = port.contract
            c.rawContractRDO = port.activeRDO != 0 ? port.activeRDO : nil
            c.activeProfileIndex = port.activePDOIndex
            c.sourceFlags = port.sourceFlags
            c.portMaxPowerMW = port.maxPowerMW
            c.sprPDOCount = port.pdoCount
            c.eprPDOCount = port.eprPDOCount
            c.capabilityMismatch = port.capMismatch
            c.fetStatus = port.fetStatus
            c.pdState = port.pdState
            c.controllerFWVersion = port.fwVersion
            c.electionFailReason = port.electionFailReason
            c.portAttachCount = port.attachCount
            c.portDetachCount = port.detachCount
            c.portHardResetCount = port.hardResetCount
            c.portI2CErrorCount = port.i2cErrorCount
            c.portShortDetectCount = port.shortDetectCount
            c.portPowerRoleSwaps = port.powerRoleSwapCount
            c.portDataRoleSwaps = port.dataRoleSwapCount
            c.srcTypes = port.srcTypes
            if let opts = portOptions, opts.portIndex == port.index {
                c.typeCRpCurrentMA = opts.typeCRpCurrentMA
                c.brickIDCurrentMA = opts.brickIDCurrentMA
            }

            let fed = fedList.first(where: { $0.index == port.index })
            if let fed {
                c.vendorID = fed.vendorID
                c.productID = fed.productID
                c.pdSpecRevision = fed.pdSpecRevision
                c.dualRolePower = fed.dualRolePower
                c.externallyPowered = fed.externalConnected
                c.portPowerRole = fed.portPowerRole
                c.partnerBatterySoC = fed.partnerSoC
                c.partnerBatteryRemainingMAh = fed.partnerRemainingMAh
                c.partnerBatteryDesignMAh = fed.partnerDesignMAh
            }

            if let ioPort = matchIOPort(for: port.index, fed: fed, ioPorts: ioPorts, totalControllers: ports.count) {
                c.portName = ioPort.displayName
                c.plugOrientation = ioPort.plugOrientation
                c.activeCable = ioPort.activeCable
                c.opticalCable = ioPort.opticalCable
                c.cableIdentity = ioPort.cableSOPPrime?.cableVDO
                c.cableProductType = ioPort.cableSOPPrime?.productTypeDescription
                c.cableVendorID = ioPort.cableSOPPrime?.vendorID
                c.cableProductID = ioPort.cableSOPPrime?.productID
                c.statusPortRole = ioPort.statusPortRole
                c.statusDataRole = ioPort.statusDataRole
                c.statusRegHex = ioPort.statusRegHex
                c.dataStatusRegHex = ioPort.dataStatusRegHex
                c.portConnectionCount = ioPort.connectionCount
                c.portPlugEventCount = ioPort.plugEventCount
                c.portOvercurrentCount = ioPort.overcurrentCount
                if let sop = ioPort.sop {
                    c.vendorID = c.vendorID ?? sop.vendorID
                    c.productID = c.productID ?? sop.productID
                    c.bcdDevice = sop.bcdDevice
                    c.certStatXID = sop.certStatXID
                    c.partnerIdentity = sop.identityHeader
                    if c.pdSpecRevision == nil, let rev = sop.specRevision, rev >= 1 {
                        c.pdSpecRevision = rev - 1
                    }
                }
            }
        }

        // Build full ports overview across all port controllers / IOPort nodes.
        if !ports.isEmpty {
            c.allPorts = ports.map { port in
                let fed = fedList.first(where: { $0.index == port.index })
                let ioPort = matchIOPort(for: port.index, fed: fed, ioPorts: ioPorts, totalControllers: ports.count)
                let connected = ioPort?.connectionActive ?? port.isPowerActive
                let vid = connected ? (ioPort?.sop?.vendorID ?? fed?.vendorID) : nil
                let pid = connected ? (ioPort?.sop?.productID ?? fed?.productID) : nil
                return PortSummary(
                    controllerIndex: port.index,
                    name: ioPort?.displayName ?? "Port #\(port.index)",
                    isActivePower: port.index == c.portIndex,
                    isConnected: connected,
                    maxPowerMW: port.maxPowerMW,
                    orientationText: ioPort?.orientationText,
                    vendorID: vid,
                    productID: pid,
                    connectionCount: ioPort?.connectionCount,
                    attachCount: port.attachCount,
                    overcurrentCount: ioPort?.overcurrentCount)
            }
        } else if !ioPorts.isEmpty {
            c.allPorts = ioPorts.enumerated().map { idx, ioPort in
                PortSummary(
                    controllerIndex: idx,
                    name: ioPort.displayName,
                    isActivePower: ioPort.powerInActive == true,
                    isConnected: ioPort.connectionActive,
                    orientationText: ioPort.orientationText,
                    vendorID: ioPort.connectionActive ? ioPort.sop?.vendorID : nil,
                    productID: ioPort.connectionActive ? ioPort.sop?.productID : nil,
                    connectionCount: ioPort.connectionCount,
                    overcurrentCount: ioPort.overcurrentCount)
            }
        }

        let hvcIndex = iops?.hvcIndex ?? reg?.hvcIndex
        if c.profiles.isEmpty {
            let menu = iops?.hvcMenu.isEmpty == false ? iops!.hvcMenu : (reg?.hvcMenu ?? [])
            c.profiles = menu.map { .fixed(voltageMV: $0.maxVoltageMV, maxCurrentMA: $0.maxCurrentMA) }
            c.profilePositions = Array(1...max(c.profiles.count, 1)).prefix(c.profiles.count).map { $0 }
            if let hvcIndex, hvcIndex >= 0, hvcIndex < c.profiles.count { c.activeProfileIndex = hvcIndex }
        } else if c.activeProfileIndex == nil {
            // Some ports omit `PortControllerActiveContractRdo` while charging; match the active
            // profile via `UsbHvcHvcIndex` or the negotiated `AdapterDetails` voltage/current.
            if let hvcIndex, hvcIndex >= 0, hvcIndex < c.profiles.count {
                c.activeProfileIndex = hvcIndex
            } else if let mv = c.voltageMV {
                c.activeProfileIndex = c.profiles.firstIndex { pdo in
                    if case let .fixed(v, i) = pdo { return v == mv && (c.currentMA == nil || i == c.currentMA) }
                    return false
                }
            }
        }
        return c
    }

    static func matchIOPort(for controllerIndex: Int, fed: FedEntry?,
                            ioPorts: [PhysicalPortInfo], totalControllers: Int) -> PhysicalPortInfo? {
        guard !ioPorts.isEmpty else { return nil }
        if ioPorts.count == totalControllers, controllerIndex < ioPorts.count {
            return ioPorts[controllerIndex]
        }
        if let byRid = ioPorts.first(where: { $0.rid == controllerIndex }) {
            return byRid
        }
        if let vid = fed?.vendorID {
            if let byVidPid = ioPorts.first(where: { $0.connectionActive && $0.sop?.vendorID == vid && ($0.sop?.productID == fed?.productID || fed?.productID == nil) }) {
                return byVidPid
            }
        }
        return nil
    }

    /// Selects the active power port from `PortControllerInfo`.
    /// Note: `BestAdapterIndex` indexes `AppleRawAdapterDetails` (connected adapters only),
    /// not the fixed physical slots of `PortControllerInfo`, and `PortControllerActiveContractRdo`
    /// may stay stale on an unplugged port while reading `0` on the currently charging port.
    /// Live active ports are therefore identified by `maxPowerMW > 0`, `fetStatus != 0`, or `loserReason == 0`.
    public static func activePort(_ ports: [PortControllerEntry]) -> PortControllerEntry? {
        let active = ports.filter(\.isPowerActive)
        if !active.isEmpty {
            return active.max { lhs, rhs in
                let lPower = lhs.maxPowerMW ?? 0
                let rPower = rhs.maxPowerMW ?? 0
                if lPower != rPower { return lPower < rPower }
                let lFet = (lhs.fetStatus ?? 0) != 0 ? 1 : 0
                let rFet = (rhs.fetStatus ?? 0) != 0 ? 1 : 0
                if lFet != rFet { return lFet < rFet }
                return (lhs.pdos.isEmpty ? 0 : 1) < (rhs.pdos.isEmpty ? 0 : 1)
            }
        }

        // Fallback when no port reports live power telemetry (e.g. legacy/synthetic inputs).
        let withContract = ports.filter { $0.activeRDO != 0 && !$0.pdos.isEmpty }
        return withContract.first
    }
}
