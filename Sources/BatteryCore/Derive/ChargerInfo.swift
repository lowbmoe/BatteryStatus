import Foundation

/// Combined summary of one physical USB-C / MagSafe port for the ports overview.
public struct PortSummary: Sendable, Codable, Equatable, Identifiable {
    public var id: Int { controllerIndex }
    public var controllerIndex: Int
    public var name: String
    public var isActivePower: Bool
    public var isPowerOut: Bool
    public var isConnected: Bool
    public var maxPowerMW: Int?
    public var powerOutLiveMW: Int?
    public var powerOutConfiguredMW: Int?
    public var portRole: String?
    public var orientationText: String?
    public var deviceName: String?
    public var vendorID: Int?
    public var productID: Int?
    public var cableCompactSummary: String?
    public var connectionCount: Int?
    public var attachCount: Int?
    public var overcurrentCount: Int?

    public init(controllerIndex: Int, name: String, isActivePower: Bool, isConnected: Bool,
                isPowerOut: Bool = false, maxPowerMW: Int? = nil,
                powerOutLiveMW: Int? = nil, powerOutConfiguredMW: Int? = nil,
                portRole: String? = nil, orientationText: String? = nil,
                deviceName: String? = nil, vendorID: Int? = nil, productID: Int? = nil,
                cableCompactSummary: String? = nil,
                connectionCount: Int? = nil, attachCount: Int? = nil, overcurrentCount: Int? = nil) {
        self.controllerIndex = controllerIndex
        self.name = name
        self.isActivePower = isActivePower
        self.isPowerOut = isPowerOut
        self.isConnected = isConnected
        self.maxPowerMW = maxPowerMW
        self.powerOutLiveMW = powerOutLiveMW
        self.powerOutConfiguredMW = powerOutConfiguredMW
        self.portRole = portRole
        self.orientationText = orientationText
        self.deviceName = deviceName
        self.vendorID = vendorID
        self.productID = productID
        self.cableCompactSummary = cableCompactSummary
        self.connectionCount = connectionCount
        self.attachCount = attachCount
        self.overcurrentCount = overcurrentCount
    }

    public var vendorName: String? { vendorID.flatMap(USBVendor.name) }
}

/// Outgoing USB-C power negotiation, live telemetry, partner identity, and cable eMarker (`SOP'`)
/// for a port where the Mac is acting as Power Source (or VCONN Source with an eMarked cable).
public struct PowerOutPortInfo: Sendable, Codable, Equatable, Identifiable {
    public var id: Int { controllerIndex }
    public var controllerIndex: Int
    public var portNumber: Int
    public var portName: String
    public var orientationText: String?
    public var portRole: String?
    public var dataRole: String?
    public var vconnActive: Bool?

    public var deviceName: String?
    public var manufacturer: String?
    public var vendorID: Int?
    public var productID: Int?
    public var bcdDevice: Int?
    public var certStatXID: UInt32?
    /// USB-PD wire Spec Revision (`0` = 1.0, `1` = 2.0, `2` = 3.0, `3` = 3.1).
    public var pdSpecRevision: Int?
    public var partnerIdentity: PDIdentityHeader?
    public var dualRolePower: Bool?
    public var usbSpeed: String?

    public var configuredVoltageMV: Int?
    public var configuredCurrentMA: Int?
    public var pdPowerMW: Int?
    public var liveVoltageMV: Int?
    public var liveCurrentMA: Int?
    public var livePowerMW: Int?
    public var filteredPowerMW: Int?
    public var usbWakePoolPowerMW: Int?
    public var usbSleepPoolPowerMW: Int?
    public var vconnCurrentMA: Int?
    public var vconnMaxCurrentMA: Int?
    public var vconnPowerMW: Int?

    public var cableVDO: PDCableVDO?
    public var cableVendorID: Int?
    public var cableProductID: Int?
    public var cableBCDDevice: Int?
    public var cableCertStatXID: UInt32?
    public var cableSpecRevision: Int?
    public var cableProductTypeDescription: String?
    public var activeCable: Bool?
    public var opticalCable: Bool?
    public var hasSOPDoublePrime: Bool

    public init(controllerIndex: Int, portNumber: Int, portName: String,
                orientationText: String? = nil, portRole: String? = nil, dataRole: String? = nil,
                vconnActive: Bool? = nil, deviceName: String? = nil, manufacturer: String? = nil,
                vendorID: Int? = nil, productID: Int? = nil, bcdDevice: Int? = nil,
                certStatXID: UInt32? = nil, pdSpecRevision: Int? = nil,
                partnerIdentity: PDIdentityHeader? = nil, dualRolePower: Bool? = nil,
                usbSpeed: String? = nil,
                configuredVoltageMV: Int? = nil, configuredCurrentMA: Int? = nil, pdPowerMW: Int? = nil,
                liveVoltageMV: Int? = nil, liveCurrentMA: Int? = nil,
                livePowerMW: Int? = nil, filteredPowerMW: Int? = nil,
                usbWakePoolPowerMW: Int? = nil, usbSleepPoolPowerMW: Int? = nil,
                vconnCurrentMA: Int? = nil, vconnMaxCurrentMA: Int? = nil, vconnPowerMW: Int? = nil,
                cableVDO: PDCableVDO? = nil, cableVendorID: Int? = nil, cableProductID: Int? = nil,
                cableBCDDevice: Int? = nil, cableCertStatXID: UInt32? = nil,
                cableSpecRevision: Int? = nil, cableProductTypeDescription: String? = nil,
                activeCable: Bool? = nil, opticalCable: Bool? = nil, hasSOPDoublePrime: Bool = false) {
        self.controllerIndex = controllerIndex
        self.portNumber = portNumber
        self.portName = portName
        self.orientationText = orientationText
        self.portRole = portRole
        self.dataRole = dataRole
        self.vconnActive = vconnActive
        self.deviceName = deviceName
        self.manufacturer = manufacturer
        self.vendorID = vendorID
        self.productID = productID
        self.bcdDevice = bcdDevice
        self.certStatXID = certStatXID
        self.pdSpecRevision = pdSpecRevision
        self.partnerIdentity = partnerIdentity
        self.dualRolePower = dualRolePower
        self.usbSpeed = usbSpeed
        self.configuredVoltageMV = configuredVoltageMV
        self.configuredCurrentMA = configuredCurrentMA
        self.pdPowerMW = pdPowerMW
        self.liveVoltageMV = liveVoltageMV
        self.liveCurrentMA = liveCurrentMA
        self.livePowerMW = livePowerMW
        self.filteredPowerMW = filteredPowerMW
        self.usbWakePoolPowerMW = usbWakePoolPowerMW
        self.usbSleepPoolPowerMW = usbSleepPoolPowerMW
        self.vconnCurrentMA = vconnCurrentMA
        self.vconnMaxCurrentMA = vconnMaxCurrentMA
        self.vconnPowerMW = vconnPowerMW
        self.cableVDO = cableVDO
        self.cableVendorID = cableVendorID
        self.cableProductID = cableProductID
        self.cableBCDDevice = cableBCDDevice
        self.cableCertStatXID = cableCertStatXID
        self.cableSpecRevision = cableSpecRevision
        self.cableProductTypeDescription = cableProductTypeDescription
        self.activeCable = activeCable
        self.opticalCable = opticalCable
        self.hasSOPDoublePrime = hasSOPDoublePrime
    }

    public var vendorName: String? { vendorID.flatMap(USBVendor.name) }
    public var vendorRegisteredName: String? { vendorID.flatMap(USBVendor.registeredName) }
    public var cableVendorName: String? { cableVendorID.flatMap(USBVendor.name) }
    public var cableVendorRegisteredName: String? { cableVendorID.flatMap(USBVendor.registeredName) }

    public var liveVoltageV: Double? { liveVoltageMV.map { Double($0) / 1000 } }
    public var liveCurrentA: Double? { liveCurrentMA.map { Double($0) / 1000 } }
    public var livePowerW: Double? { livePowerMW.map { Double($0) / 1000 } }
    public var filteredPowerW: Double? { filteredPowerMW.map { Double($0) / 1000 } }
    public var configuredVoltageV: Double? { configuredVoltageMV.map { Double($0) / 1000 } }
    public var configuredCurrentA: Double? { configuredCurrentMA.map { Double($0) / 1000 } }
    public var negotiatedPowerW: Double? {
        if let pd = pdPowerMW, pd > 0 { return Double(pd) / 1000 }
        if let v = configuredVoltageMV, let i = configuredCurrentMA, v > 0, i > 0 {
            return Double(v * i) / 1_000_000
        }
        return nil
    }

    public var titleText: String {
        if let name = deviceName, !name.isEmpty { return name }
        if let type = partnerIdentity?.productTypeName {
            if let vendor = manufacturer ?? vendorName { return "\(vendor) \(type)" }
            return type
        }
        if let vendor = manufacturer ?? vendorName { return "\(vendor) USB-C Device" }
        return "USB-C Device"
    }

    public var negotiatedContractText: String? {
        if let v = configuredVoltageMV, let i = configuredCurrentMA {
            let va = "\(Format.compactVolts(v)) × \(Format.compactAmps(i))"
            if let w = negotiatedPowerW {
                return "\(va) (\(Format.watts(w, decimals: w.rounded() == w ? 0 : 1)))"
            }
            return va
        }
        if let w = negotiatedPowerW {
            return Format.watts(w, decimals: w.rounded() == w ? 0 : 1)
        }
        return nil
    }

    public var roleSummary: String? {
        var parts: [String] = []
        if let p = portRole { parts.append(p) }
        if let d = dataRole { parts.append(d) }
        if vconnActive == true { parts.append("VCONN") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    public var hasCableMarker: Bool {
        cableVDO != nil || cableVendorID != nil || cableProductID != nil || cableProductTypeDescription != nil
    }

    public var cableSummary: String? {
        if let vdo = cableVDO { return vdo.summary }
        if let desc = cableProductTypeDescription, !desc.isEmpty { return desc }
        if opticalCable == true { return "Optical Cable" }
        if activeCable == true { return "Active Cable" }
        return nil
    }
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
    public var statusPortRole: String?
    public var statusDataRole: String?
    public var vconnActive: Bool?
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
    /// Cable eMarker VDO decoded from `SOP'` on the active charging port (when macOS is VCONN source / exposes `SOP'`).
    public var cableVDO: PDCableVDO?
    public var cableVendorID: Int?
    public var cableProductID: Int?
    public var cableBCDDevice: Int?
    public var cableCertStatXID: UInt32?
    public var cableSpecRevision: Int?
    public var cableProductTypeDescription: String?
    public var activeCable: Bool?
    public var opticalCable: Bool?
    public var hasSOPDoublePrime: Bool = false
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
    public var vendorRegisteredName: String? { vendorID.flatMap(USBVendor.registeredName) }
    public var cableVendorName: String? { cableVendorID.flatMap(USBVendor.name) }
    public var cableVendorRegisteredName: String? { cableVendorID.flatMap(USBVendor.registeredName) }

    public var cableSummary: String? {
        if let vdo = cableVDO { return vdo.summary }
        if let desc = cableProductTypeDescription, !desc.isEmpty { return desc }
        if opticalCable == true { return "Optical Cable" }
        if activeCable == true { return "Active Cable" }
        return nil
    }

    public var familyName: String? { familyCode.flatMap(AdapterFamilyCode.name) }

    public var orientationText: String? {
        switch plugOrientation {
        case 1: return "CC1"
        case 2: return "CC2"
        default: return nil
        }
    }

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

public enum ChargerResolver {
    /// Merges charger data. Precedence: IOPS adapter details → registry `AdapterDetails`
    /// → system_profiler → decoded USB-PD & `IOPort` data. Nothing is reported while disconnected,
    /// because the port controller keeps the last contract after unplugging.
    public static func resolve(connected: Bool, iops: AdapterDetails?, battery: BatteryInfo?,
                               apple: AppleReport?, ioPorts: [PhysicalPortInfo] = [],
                               portOptions: PortSMCOptions? = nil,
                               livePowerOut: [LivePortPowerOut] = []) -> ChargerInfo {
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
                c.statusPortRole = ioPort.statusPortRole
                c.statusDataRole = ioPort.statusDataRole
                c.vconnActive = ioPort.statusVconnActive
                c.statusRegHex = ioPort.statusRegHex
                c.dataStatusRegHex = ioPort.dataStatusRegHex
                c.portConnectionCount = ioPort.connectionCount
                c.portPlugEventCount = ioPort.plugEventCount
                c.portOvercurrentCount = ioPort.overcurrentCount
                c.activeCable = ioPort.activeCable
                c.opticalCable = ioPort.opticalCable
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
                if let sopP = ioPort.cableSOPPrime {
                    c.cableVDO = sopP.cableVDO
                    c.cableVendorID = sopP.vendorID
                    c.cableProductID = sopP.productID
                    c.cableBCDDevice = sopP.bcdDevice
                    c.cableCertStatXID = sopP.certStatXID
                    c.cableSpecRevision = sopP.specRevision.flatMap { $0 >= 1 ? $0 - 1 : nil }
                    c.cableProductTypeDescription = sopP.productTypeDescription
                }
                c.hasSOPDoublePrime = ioPort.cableSOPDoublePrime != nil || (c.cableVDO?.sopDoublePrimePresent == true)
            }
        }

        // Build full ports overview across all port controllers / IOPort nodes.
        c.allPorts = resolvePortSummaries(battery: battery, ioPorts: ioPorts,
                                          activePowerInPortIndex: c.portIndex,
                                          livePowerOut: livePowerOut)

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

    /// Resolves all physical ports (both Power In, Power Out, connected data/eMarker, and idle),
    /// regardless of whether an external charger is currently connected.
    /// Live 1 Hz SMC readings (`livePowerOut`) override stale `PowerOutDetails` and immediately
    /// reflect plug-in / unplug transitions before `AppleSmartBattery` flushes (~30 s).
    public static func resolvePortSummaries(battery: BatteryInfo?, ioPorts: [PhysicalPortInfo],
                                            activePowerInPortIndex: Int?,
                                            livePowerOut: [LivePortPowerOut] = []) -> [PortSummary] {
        let ports = battery?.ports ?? []
        let fedList = battery?.fed ?? []
        let powerOutList = battery?.powerOut ?? []

        if !ports.isEmpty {
            return ports.map { port in
                let fed = fedList.first(where: { $0.index == port.index })
                let ioPort = matchIOPort(for: port.index, fed: fed, ioPorts: ioPorts, totalControllers: ports.count)
                let liveSMC = matchLivePowerOut(for: port.index, ioPort: ioPort, livePowerOut: livePowerOut)
                let smcUnplugged = liveSMC.map { !$0.isPluggedIn && !$0.isActiveSource } ?? false
                let pOut = smcUnplugged ? nil : matchPowerOut(for: port.index, ioPort: ioPort, powerOut: powerOutList)
                let isPowerIn = activePowerInPortIndex == port.index
                let isPowerOut = !isPowerIn && !smcUnplugged && (
                    (liveSMC?.isActiveSource == true)
                    || pOut != nil
                    || (ioPort?.connectionActive == true && ioPort?.statusPortRole == "Source")
                )
                let connected = isPowerIn || isPowerOut || (!smcUnplugged && (ioPort?.connectionActive == true || liveSMC?.isPluggedIn == true))
                let vid = connected ? (ioPort?.sop?.vendorID ?? ioPort?.usbDevice?.vendorID ?? fed?.vendorID) : nil
                let pid = connected ? (ioPort?.sop?.productID ?? ioPort?.usbDevice?.productID ?? fed?.productID) : nil
                let role = connected ? (isPowerOut ? "Source" : (ioPort?.statusPortRole ?? Format.powerRole(fed?.portPowerRole))) : nil
                let cableCompact: String? = {
                    guard connected else { return nil }
                    if let vdo = ioPort?.cableSOPPrime?.cableVDO { return vdo.badgeSummary }
                    if let sum = ioPort?.cableSummary { return sum }
                    if ioPort?.statusVconnActive == true { return "No eMarker" }
                    return nil
                }()
                let liveOutMW = isPowerOut ? (liveSMC?.livePowerMW ?? pOut?.livePowerMW) : nil
                let cfgOutMW: Int? = if isPowerOut {
                    liveSMC?.pdPowerMW ?? pOut?.pdPowerMW ?? pOut.flatMap {
                        guard let v = $0.configuredVoltageMV, let i = $0.configuredCurrentMA else { return nil }
                        return v * i / 1000
                    }
                } else {
                    nil
                }
                return PortSummary(
                    controllerIndex: port.index,
                    name: ioPort?.displayName ?? "Port #\(port.index)",
                    isActivePower: isPowerIn,
                    isConnected: connected,
                    isPowerOut: isPowerOut,
                    maxPowerMW: isPowerIn ? port.maxPowerMW : nil,
                    powerOutLiveMW: liveOutMW,
                    powerOutConfiguredMW: cfgOutMW,
                    portRole: role,
                    orientationText: connected ? ioPort?.orientationText : nil,
                    deviceName: connected ? ioPort?.usbDevice?.productName : nil,
                    vendorID: vid,
                    productID: pid,
                    cableCompactSummary: cableCompact,
                    connectionCount: ioPort?.connectionCount,
                    attachCount: port.attachCount,
                    overcurrentCount: ioPort?.overcurrentCount)
            }
        } else if !ioPorts.isEmpty {
            return ioPorts.enumerated().map { idx, ioPort in
                let liveSMC = matchLivePowerOut(for: idx, ioPort: ioPort, livePowerOut: livePowerOut)
                let smcUnplugged = liveSMC.map { !$0.isPluggedIn && !$0.isActiveSource } ?? false
                let pOut = smcUnplugged ? nil : matchPowerOut(for: idx, ioPort: ioPort, powerOut: powerOutList)
                let isPowerIn = activePowerInPortIndex == idx || ioPort.powerInActive == true
                let isPowerOut = !isPowerIn && !smcUnplugged && (
                    (liveSMC?.isActiveSource == true)
                    || pOut != nil
                    || (ioPort.connectionActive && ioPort.statusPortRole == "Source")
                )
                let connected = isPowerIn || isPowerOut || (!smcUnplugged && (ioPort.connectionActive || liveSMC?.isPluggedIn == true))
                let cableCompact: String? = {
                    guard connected else { return nil }
                    if let vdo = ioPort.cableSOPPrime?.cableVDO { return vdo.badgeSummary }
                    if let sum = ioPort.cableSummary { return sum }
                    if ioPort.statusVconnActive == true { return "No eMarker" }
                    return nil
                }()
                return PortSummary(
                    controllerIndex: idx,
                    name: ioPort.displayName,
                    isActivePower: isPowerIn,
                    isConnected: connected,
                    isPowerOut: isPowerOut,
                    powerOutLiveMW: isPowerOut ? (liveSMC?.livePowerMW ?? pOut?.livePowerMW) : nil,
                    powerOutConfiguredMW: isPowerOut ? (liveSMC?.pdPowerMW ?? pOut?.pdPowerMW) : nil,
                    portRole: connected ? (isPowerOut ? "Source" : ioPort.statusPortRole) : nil,
                    orientationText: connected ? ioPort.orientationText : nil,
                    deviceName: connected ? ioPort.usbDevice?.productName : nil,
                    vendorID: connected ? (ioPort.sop?.vendorID ?? ioPort.usbDevice?.vendorID) : nil,
                    productID: connected ? (ioPort.sop?.productID ?? ioPort.usbDevice?.productID) : nil,
                    cableCompactSummary: cableCompact,
                    connectionCount: ioPort.connectionCount,
                    overcurrentCount: ioPort.overcurrentCount)
            }
        } else if !livePowerOut.isEmpty {
            return livePowerOut.filter(\.isActiveSource).map { liveSMC in
                PortSummary(
                    controllerIndex: liveSMC.controllerIndex,
                    name: "USB-C #\(liveSMC.portIndex)",
                    isActivePower: false,
                    isConnected: true,
                    isPowerOut: true,
                    powerOutLiveMW: liveSMC.livePowerMW,
                    powerOutConfiguredMW: liveSMC.pdPowerMW,
                    portRole: "Source")
            }
        } else if !powerOutList.isEmpty {
            return powerOutList.map { pOut in
                let idx = max(0, pOut.portIndex - 1)
                return PortSummary(
                    controllerIndex: idx,
                    name: "USB-C #\(pOut.portIndex)",
                    isActivePower: false,
                    isConnected: true,
                    isPowerOut: true,
                    powerOutLiveMW: pOut.livePowerMW,
                    powerOutConfiguredMW: pOut.pdPowerMW,
                    portRole: "Source")
            }
        }
        return []
    }

    /// Resolves all ports where the Mac is acting as Power Source (from live 1 Hz SMC `D<p>J*`,
    /// `PowerOutDetails`, or `IOPort` `Source` role) or has a non-charging connected cable with an eMarker (`SOP'`).
    public static func resolvePowerOutPorts(battery: BatteryInfo?, ioPorts: [PhysicalPortInfo],
                                            activePowerInPortIndex: Int?,
                                            livePowerOut: [LivePortPowerOut] = []) -> [PowerOutPortInfo] {
        let ports = battery?.ports ?? []
        let fedList = battery?.fed ?? []
        let powerOutList = battery?.powerOut ?? []
        var result: [PowerOutPortInfo] = []
        var matchedPowerOutIndices: Set<Int> = []
        var matchedLiveIndices: Set<Int> = []

        func makePort(controllerIndex: Int, ioPort: PhysicalPortInfo?, fed: FedEntry?,
                      pOut: PowerOutEntry?, liveSMC: LivePortPowerOut?) -> PowerOutPortInfo {
            let portNum = ioPort?.portNumber ?? liveSMC?.portIndex ?? pOut?.portIndex ?? (controllerIndex + 1)
            let portName = ioPort?.displayName ?? "USB-C #\(portNum)"
            let sop = ioPort?.sop
            let sopP = ioPort?.cableSOPPrime
            let usb = ioPort?.usbDevice
            let vid = sop?.vendorID ?? fed?.vendorID ?? usb?.vendorID
            let pid = sop?.productID ?? fed?.productID ?? usb?.productID
            let pdRev = fed?.pdSpecRevision ?? sop?.specRevision.flatMap { $0 >= 1 ? $0 - 1 : nil }
            let role = ioPort?.statusPortRole
                ?? (liveSMC?.isActiveSource == true ? "Source" : nil)
                ?? Format.powerRole(fed?.portPowerRole)
                ?? (pOut != nil ? "Source" : nil)
            let cableVDO = sopP?.cableVDO

            // Live 1 Hz SMC readings take precedence over ~30 s AppleSmartBattery.PowerOutDetails.
            let useLive = liveSMC?.isActiveSource == true
            let livePDMW = useLive ? liveSMC?.pdPowerMW : nil
            let pdPowerMW = livePDMW ?? pOut?.pdPowerMW
            let cfgVoltageMV = pOut?.configuredVoltageMV ?? (pdPowerMW != nil ? 5000 : nil)
            // If live SMC PD budget changed (e.g. multi-port throttling 15 W → 7.5 W) before
            // PowerOutDetails flushes, recompute configured current from live `pdPowerMW` instead
            // of mixing stale 3 A with live 7.5 W.
            let cfgCurrentMA: Int? = if let livePDMW, livePDMW > 0, let v = cfgVoltageMV, v > 0,
                                        pOut?.pdPowerMW != livePDMW {
                livePDMW * 1000 / v
            } else {
                pOut?.configuredCurrentMA ?? pdPowerMW.flatMap { mw in
                    guard let v = cfgVoltageMV, v > 0, mw > 0 else { return nil }
                    return mw * 1000 / v
                }
            }
            let liveVoltageMV = (useLive ? liveSMC?.liveVoltageMV : nil) ?? pOut?.liveVoltageMV
            let liveCurrentMA = (useLive ? liveSMC?.liveCurrentMA : nil) ?? pOut?.liveCurrentMA
            let livePowerMW = (useLive ? liveSMC?.livePowerMW : nil) ?? pOut?.livePowerMW
            let wakePoolMW = (useLive ? liveSMC?.usbWakePoolPowerMW : nil) ?? pOut?.usbWakePoolPowerMW
            let sleepPoolMW = (useLive ? liveSMC?.usbSleepPoolPowerMW : nil) ?? pOut?.usbSleepPoolPowerMW

            return PowerOutPortInfo(
                controllerIndex: controllerIndex,
                portNumber: portNum,
                portName: portName,
                orientationText: ioPort?.orientationText,
                portRole: role,
                dataRole: ioPort?.statusDataRole,
                vconnActive: ioPort?.statusVconnActive,
                deviceName: usb?.productName,
                manufacturer: usb?.manufacturer,
                vendorID: vid,
                productID: pid,
                bcdDevice: sop?.bcdDevice,
                certStatXID: sop?.certStatXID,
                pdSpecRevision: pdRev,
                partnerIdentity: sop?.identityHeader,
                dualRolePower: fed?.dualRolePower,
                usbSpeed: usb?.speedSummary,
                configuredVoltageMV: cfgVoltageMV,
                configuredCurrentMA: cfgCurrentMA,
                pdPowerMW: pdPowerMW,
                liveVoltageMV: liveVoltageMV,
                liveCurrentMA: liveCurrentMA,
                livePowerMW: livePowerMW,
                filteredPowerMW: pOut?.filteredPowerMW,
                usbWakePoolPowerMW: wakePoolMW,
                usbSleepPoolPowerMW: sleepPoolMW,
                vconnCurrentMA: pOut?.vconnCurrentMA,
                vconnMaxCurrentMA: pOut?.vconnMaxCurrentMA,
                vconnPowerMW: pOut?.vconnPowerMW,
                cableVDO: cableVDO,
                cableVendorID: sopP?.vendorID,
                cableProductID: sopP?.productID,
                cableBCDDevice: sopP?.bcdDevice,
                cableCertStatXID: sopP?.certStatXID,
                cableSpecRevision: sopP?.specRevision.flatMap { $0 >= 1 ? $0 - 1 : nil },
                cableProductTypeDescription: sopP?.productTypeDescription,
                activeCable: ioPort?.activeCable,
                opticalCable: ioPort?.opticalCable,
                hasSOPDoublePrime: ioPort?.cableSOPDoublePrime != nil || (cableVDO?.sopDoublePrimePresent == true))
        }

        if !ports.isEmpty {
            for port in ports {
                if activePowerInPortIndex == port.index { continue }
                let fed = fedList.first(where: { $0.index == port.index })
                let ioPort = matchIOPort(for: port.index, fed: fed, ioPorts: ioPorts, totalControllers: ports.count)
                let liveSMC = matchLivePowerOut(for: port.index, ioPort: ioPort, livePowerOut: livePowerOut)
                if let liveSMC { matchedLiveIndices.insert(liveSMC.controllerIndex) }
                let smcUnplugged = liveSMC.map { !$0.isPluggedIn && !$0.isActiveSource } ?? false
                let pOut = matchPowerOut(for: port.index, ioPort: ioPort, powerOut: powerOutList)
                if let pOut { matchedPowerOutIndices.insert(pOut.portIndex) }
                guard !smcUnplugged else { continue }
                let isSource = (liveSMC?.isActiveSource == true)
                    || pOut != nil
                    || (ioPort?.connectionActive == true && (ioPort?.statusPortRole == "Source" || fed?.portPowerRole == 1))
                let hasCable = ioPort?.connectionActive == true && ioPort?.cableSOPPrime != nil
                guard isSource || hasCable else { continue }
                result.append(makePort(controllerIndex: port.index, ioPort: ioPort, fed: fed, pOut: pOut, liveSMC: liveSMC))
            }
        } else if !ioPorts.isEmpty {
            for (idx, ioPort) in ioPorts.enumerated() {
                if activePowerInPortIndex == idx || ioPort.powerInActive == true { continue }
                let liveSMC = matchLivePowerOut(for: idx, ioPort: ioPort, livePowerOut: livePowerOut)
                if let liveSMC { matchedLiveIndices.insert(liveSMC.controllerIndex) }
                let smcUnplugged = liveSMC.map { !$0.isPluggedIn && !$0.isActiveSource } ?? false
                let pOut = matchPowerOut(for: idx, ioPort: ioPort, powerOut: powerOutList)
                if let pOut { matchedPowerOutIndices.insert(pOut.portIndex) }
                guard !smcUnplugged else { continue }
                let isSource = (liveSMC?.isActiveSource == true)
                    || pOut != nil
                    || (ioPort.connectionActive && ioPort.statusPortRole == "Source")
                let hasCable = ioPort.connectionActive && ioPort.cableSOPPrime != nil
                guard isSource || hasCable else { continue }
                result.append(makePort(controllerIndex: idx, ioPort: ioPort, fed: nil, pOut: pOut, liveSMC: liveSMC))
            }
        }

        // Any active SMC outgoing port not matched to a PortController/IOPort slot still surfaces.
        for liveSMC in livePowerOut where liveSMC.isActiveSource && !matchedLiveIndices.contains(liveSMC.controllerIndex) {
            if activePowerInPortIndex == liveSMC.controllerIndex { continue }
            let pOut = powerOutList.first(where: { $0.portIndex == liveSMC.portIndex })
            if let pOut { matchedPowerOutIndices.insert(pOut.portIndex) }
            result.append(makePort(controllerIndex: liveSMC.controllerIndex, ioPort: nil, fed: nil, pOut: pOut, liveSMC: liveSMC))
        }

        // Any PowerOutDetails entry that didn't match a PortController/IOPort/SMC slot still surfaces
        // unless SMC explicitly reports that port as unplugged.
        for pOut in powerOutList where !matchedPowerOutIndices.contains(pOut.portIndex) {
            let idx = max(0, pOut.portIndex - 1)
            if let liveSMC = livePowerOut.first(where: { $0.controllerIndex == idx }),
               !liveSMC.isPluggedIn && !liveSMC.isActiveSource {
                continue
            }
            result.append(makePort(controllerIndex: idx, ioPort: nil, fed: nil, pOut: pOut, liveSMC: nil))
        }

        return result.sorted { $0.controllerIndex < $1.controllerIndex }
    }

    static func matchLivePowerOut(for controllerIndex: Int, ioPort: PhysicalPortInfo?,
                                  livePowerOut: [LivePortPowerOut]) -> LivePortPowerOut? {
        guard !livePowerOut.isEmpty else { return nil }
        if let ioPort {
            if ioPort.portType.localizedCaseInsensitiveContains("MagSafe") { return nil }
            if let byNum = livePowerOut.first(where: { $0.portIndex == ioPort.portNumber }) {
                return byNum
            }
        }
        return livePowerOut.first(where: { $0.controllerIndex == controllerIndex })
    }

    static func matchPowerOut(for controllerIndex: Int, ioPort: PhysicalPortInfo?,
                              powerOut: [PowerOutEntry]) -> PowerOutEntry? {
        guard !powerOut.isEmpty else { return nil }
        if let ioPort {
            // MagSafe ports cannot source USB-C Power Out; avoid colliding MagSafe #1 with USB-C #1.
            if ioPort.portType.localizedCaseInsensitiveContains("MagSafe") { return nil }
            if let byNum = powerOut.first(where: { $0.portIndex == ioPort.portNumber }) {
                return byNum
            }
        }
        return powerOut.first(where: { $0.portIndex == controllerIndex + 1 })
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
                let lElected = lhs.loserReason == 0 ? 1 : 0
                let rElected = rhs.loserReason == 0 ? 1 : 0
                if lElected != rElected { return lElected < rElected }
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
