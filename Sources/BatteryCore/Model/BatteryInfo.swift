import Foundation

/// Slow-changing telemetry the battery controller publishes (refreshes roughly once a minute).
public struct PowerTelemetry: Sendable, Codable, Equatable {
    public var systemLoadW: Double?
    public var systemPowerInW: Double?
    public var batteryPowerW: Double?
    public var systemVoltageInV: Double?
    public var systemCurrentInA: Double?
    public var adapterEfficiencyLossW: Double?

    public init(systemLoadW: Double? = nil, systemPowerInW: Double? = nil, batteryPowerW: Double? = nil,
                systemVoltageInV: Double? = nil, systemCurrentInA: Double? = nil, adapterEfficiencyLossW: Double? = nil) {
        self.systemLoadW = systemLoadW
        self.systemPowerInW = systemPowerInW
        self.batteryPowerW = batteryPowerW
        self.systemVoltageInV = systemVoltageInV
        self.systemCurrentInA = systemCurrentInA
        self.adapterEfficiencyLossW = adapterEfficiencyLossW
    }
}

/// One entry of the USB high-voltage-charging menu in `AdapterDetails.UsbHvcMenu`.
public struct HVCEntry: Sendable, Codable, Equatable {
    public var index: Int
    public var maxVoltageMV: Int
    public var maxCurrentMA: Int
}

/// Power adapter description from `IOPSCopyExternalPowerAdapterDetails()` or `AdapterDetails`.
public struct AdapterDetails: Sendable, Codable, Equatable {
    public var name: String?
    public var manufacturer: String?
    public var model: String?
    public var serial: String?
    public var firmwareVersion: String?
    public var hardwareVersion: String?
    public var adapterDescription: String?
    public var watts: Int?
    public var voltageMV: Int?
    public var currentMA: Int?
    public var familyCode: Int?
    public var adapterID: Int?
    public var adapterPowerTier: Int?
    public var pmuConfigurationMA: Int?
    public var isWireless: Bool?
    public var hvcMenu: [HVCEntry] = []
    public var hvcIndex: Int?

    public init() {}

    /// True when the dictionary describes an actual adapter, not just `{FamilyCode = 0}`.
    public var isMeaningful: Bool {
        watts != nil || name != nil || voltageMV != nil || currentMA != nil || !hvcMenu.isEmpty
    }

    public static func parse(_ dict: [String: Any]?) -> AdapterDetails? {
        guard let dict else { return nil }
        var a = AdapterDetails()
        a.name = PV.string(dict["Name"])
        a.manufacturer = PV.string(dict["Manufacturer"])
        a.model = PV.string(dict["Model"])
        a.serial = PV.string(dict["SerialString"]) ?? PV.string(dict["SerialNumber"])
        a.firmwareVersion = PV.string(dict["FwVersion"])
        a.hardwareVersion = PV.string(dict["HwVersion"])
        a.adapterDescription = PV.string(dict["Description"])
        a.watts = PV.int(dict["Watts"]).flatMap { $0 > 0 ? $0 : nil }
        a.voltageMV = (PV.int(dict["AdapterVoltage"]) ?? PV.int(dict["Voltage"])).flatMap { $0 > 0 ? $0 : nil }
        a.currentMA = PV.int(dict["Current"]).flatMap { $0 > 0 ? $0 : nil }
        a.familyCode = PV.int(dict["FamilyCode"]).flatMap { $0 != 0 ? $0 : nil }
        a.adapterID = PV.int(dict["AdapterID"])
        a.adapterPowerTier = PV.int(dict["AdapterPowerTier"])
        a.pmuConfigurationMA = PV.int(dict["PMUConfiguration"]).flatMap { $0 > 0 ? $0 : nil }
        a.isWireless = PV.bool(dict["IsWireless"])
        a.hvcMenu = (PV.array(dict["UsbHvcMenu"]) ?? []).compactMap { item in
            guard let d = PV.dict(item), let v = PV.int(d["MaxVoltage"]), let i = PV.int(d["MaxCurrent"]) else { return nil }
            return HVCEntry(index: PV.int(d["Index"]) ?? 0, maxVoltageMV: v, maxCurrentMA: i)
        }
        a.hvcIndex = PV.int(dict["UsbHvcHvcIndex"])
        return a.isMeaningful ? a : nil
    }
}

/// One USB-C / MagSafe port controller entry from `PortControllerInfo`.
public struct PortControllerEntry: Sendable, Codable, Equatable {
    public var index: Int
    public var activeRDO: UInt32
    /// Raw PDO words as stored in the registry (13 slots: 0..6 SPR, 7..12 EPR; may be negative Int32s).
    public var pdoRaw: [Int]
    public var pdoCount: Int
    public var eprPDOCount: Int
    public var maxPowerMW: Int?
    /// `PortControllerFetStatus`: `0` when input FET is open/off; non-zero when conducting.
    public var fetStatus: Int?
    /// `PortControllerLoserReason`: `0` when elected as the active power port; non-zero otherwise.
    public var loserReason: Int?
    /// `PortControllerPDst`: USB-PD policy engine state (`0` when inactive).
    public var pdState: Int?
    /// `PortControllerPowerState`; often `0xFF` (255) on Apple Silicon.
    public var powerState: Int?
    /// `PortControllerCapMismatch`: true when sink demanded more than source offered.
    public var capMismatch: Bool?
    /// `PortControllerFwVersion`: Ace/HPM port controller packed firmware version.
    public var fwVersion: Int?
    public var attachCount: Int?
    public var detachCount: Int?
    public var hardResetCount: Int?
    public var powerRoleSwapCount: Int?
    public var dataRoleSwapCount: Int?
    public var i2cErrorCount: Int?
    public var shortDetectCount: Int?
    public var electionFailReason: Int?
    public var srcTypes: Int?
    public var portMode: Int?

    public init(index: Int, activeRDO: UInt32, pdoRaw: [Int], pdoCount: Int, eprPDOCount: Int,
                maxPowerMW: Int?, fetStatus: Int? = nil, loserReason: Int? = nil,
                pdState: Int? = nil, powerState: Int? = nil, capMismatch: Bool? = nil,
                fwVersion: Int? = nil, attachCount: Int? = nil, detachCount: Int? = nil,
                hardResetCount: Int? = nil, powerRoleSwapCount: Int? = nil,
                dataRoleSwapCount: Int? = nil, i2cErrorCount: Int? = nil,
                shortDetectCount: Int? = nil, electionFailReason: Int? = nil,
                srcTypes: Int? = nil, portMode: Int? = nil) {
        self.index = index
        self.activeRDO = activeRDO
        self.pdoRaw = pdoRaw
        self.pdoCount = pdoCount
        self.eprPDOCount = eprPDOCount
        self.maxPowerMW = maxPowerMW
        self.fetStatus = fetStatus
        self.loserReason = loserReason
        self.pdState = pdState
        self.powerState = powerState
        self.capMismatch = capMismatch
        self.fwVersion = fwVersion
        self.attachCount = attachCount
        self.detachCount = detachCount
        self.hardResetCount = hardResetCount
        self.powerRoleSwapCount = powerRoleSwapCount
        self.dataRoleSwapCount = dataRoleSwapCount
        self.i2cErrorCount = i2cErrorCount
        self.shortDetectCount = shortDetectCount
        self.electionFailReason = electionFailReason
        self.srcTypes = srcTypes
        self.portMode = portMode
    }

    /// Decoded capability flags from Fixed Supply PDO #1 (slot 0).
    public var sourceFlags: PDSourceFlags? {
        guard let first = pdoRaw.first else { return nil }
        return USBPD.decodeSourceFlags(UInt32(truncatingIfNeeded: first))
    }

    /// True when the port reports an active power budget, closed input FET, or elected-winner status.
    public var isPowerActive: Bool {
        (maxPowerMW ?? 0) > 0 || (fetStatus ?? 0) != 0 || loserReason == 0
    }

    /// Sparse slot array preserving 1-based USB-PD object positions across SPR (0..6) and EPR (7..12).
    public var pdoSlots: [PDObject?] {
        USBPD.decodePDOSlots(pdoRaw)
    }

    /// Compact list of all non-empty PDOs (including PPS APDOs and EPR PDOs after zero SPR slots).
    public var pdos: [PDObject] {
        pdoSlots.compactMap { $0 }
    }

    public var contract: PDContract? { USBPD.decodeRDO(activeRDO, slots: pdoSlots) }

    /// 0-based index into `pdos` corresponding to `contract.objectPosition`, accounting for sparse zero slots.
    public var activePDOIndex: Int? {
        guard let pos = contract?.objectPosition, pos >= 1 else { return nil }
        let slots = pdoSlots
        let targetSlot = pos - 1
        guard targetSlot < slots.count, slots[targetSlot] != nil else { return nil }
        return slots.prefix(targetSlot).reduce(0) { $0 + ($1 != nil ? 1 : 0) }
    }
}

/// USB-PD partner identity from `FedDetails`.
public struct FedEntry: Sendable, Codable, Equatable {
    public var index: Int
    public var vendorID: Int?
    public var productID: Int?
    public var pdSpecRevision: Int?
    public var externalConnected: Bool?
    public var dualRolePower: Bool?
    public var portPowerRole: Int?
    public var partnerSoC: Int?
    public var partnerRemainingMAh: Int?
    public var partnerDesignMAh: Int?

    public init(index: Int, vendorID: Int? = nil, productID: Int? = nil, pdSpecRevision: Int? = nil,
                externalConnected: Bool? = nil, dualRolePower: Bool? = nil, portPowerRole: Int? = nil,
                partnerSoC: Int? = nil, partnerRemainingMAh: Int? = nil, partnerDesignMAh: Int? = nil) {
        self.index = index
        self.vendorID = vendorID
        self.productID = productID
        self.pdSpecRevision = pdSpecRevision
        self.externalConnected = externalConnected
        self.dualRolePower = dualRolePower
        self.portPowerRole = portPowerRole
        self.partnerSoC = partnerSoC
        self.partnerRemainingMAh = partnerRemainingMAh
        self.partnerDesignMAh = partnerDesignMAh
    }
}

/// Input Power Distribution (`PowerDistribution` dictionary in `AppleSmartBattery`).
public struct PowerDistributionInfo: Sendable, Codable, Equatable {
    public var chargingAllowed: Bool?
    public var inputCurrentMA: Int?
    public var inputPowerMW: Int?
    public var inputVoltageMV: Int?
    public var ratioPercent: Int?
    /// `IPDRatioOverride`; nil when `255` (`0xFF`, no override).
    public var ratioOverride: Int?
    public var wattageOverrideMW: Int?

    public init(chargingAllowed: Bool? = nil, inputCurrentMA: Int? = nil, inputPowerMW: Int? = nil,
                inputVoltageMV: Int? = nil, ratioPercent: Int? = nil, ratioOverride: Int? = nil,
                wattageOverrideMW: Int? = nil) {
        self.chargingAllowed = chargingAllowed
        self.inputCurrentMA = inputCurrentMA
        self.inputPowerMW = inputPowerMW
        self.inputVoltageMV = inputVoltageMV
        self.ratioPercent = ratioPercent
        self.ratioOverride = ratioOverride
        self.wattageOverrideMW = wattageOverrideMW
    }

    public var inputPowerW: Double? { inputPowerMW.map { Double($0) / 1000 } }
    public var inputVoltageV: Double? { inputVoltageMV.map { Double($0) / 1000 } }
    public var inputCurrentA: Double? { inputCurrentMA.map { Double($0) / 1000 } }

    public static func parse(_ dict: [String: Any]?) -> PowerDistributionInfo? {
        guard let dict, !dict.isEmpty else { return nil }
        let ratioOvr = PV.int(dict["IPDRatioOverride"]).flatMap { $0 != 255 ? $0 : nil }
        return PowerDistributionInfo(
            chargingAllowed: PV.bool(dict["IPDChargingAllowed"]),
            inputCurrentMA: PV.int(dict["IPDInputCurrent"]).flatMap { $0 > 0 ? $0 : nil },
            inputPowerMW: PV.int(dict["IPDInputPower"]).flatMap { $0 > 0 ? $0 : nil },
            inputVoltageMV: PV.int(dict["IPDInputVoltage"]).flatMap { $0 > 0 ? $0 : nil },
            ratioPercent: PV.int(dict["IPDRatio"]),
            ratioOverride: ratioOvr,
            wattageOverrideMW: PV.int(dict["IPDWattageOverride"]).flatMap { $0 > 0 ? $0 : nil })
    }
}

/// Charger controller telemetry (`ChargerData` + top-level charger keys in `AppleSmartBattery`).
public struct ChargerControllerInfo: Sendable, Codable, Equatable {
    public var isCharging: Bool?
    public var externalChargeCapable: Bool?
    public var notChargingReason: Int?
    public var slowChargingReason: Int?
    /// `ChargerData.PMUConfiguration` (mA, SMC `CHI1`).
    public var pmuConfigurationMA: Int?
    /// `ChargerData.PMUConfigured` (mA, SMC `CHA1`).
    public var pmuConfiguredMA: Int?
    /// Top-level `ChargerConfiguration` (SMC `CHCR`).
    public var chargerConfiguration: Int?
    /// `ChargerData.TimeChargingThermallyLimited` (seconds, SMC `CHTC`).
    public var timeThermallyLimitedSec: Int?

    public init(isCharging: Bool? = nil, externalChargeCapable: Bool? = nil,
                notChargingReason: Int? = nil, slowChargingReason: Int? = nil,
                pmuConfigurationMA: Int? = nil, pmuConfiguredMA: Int? = nil,
                chargerConfiguration: Int? = nil, timeThermallyLimitedSec: Int? = nil) {
        self.isCharging = isCharging
        self.externalChargeCapable = externalChargeCapable
        self.notChargingReason = notChargingReason
        self.slowChargingReason = slowChargingReason
        self.pmuConfigurationMA = pmuConfigurationMA
        self.pmuConfiguredMA = pmuConfiguredMA
        self.chargerConfiguration = chargerConfiguration
        self.timeThermallyLimitedSec = timeThermallyLimitedSec
    }
}

/// One active outgoing USB-C power port from `AppleSmartBattery.PowerOutDetails` (Mac acting as Source).
public struct PowerOutEntry: Sendable, Codable, Equatable {
    /// 1-based physical port index published by macOS (e.g. `3` → `Port-USB-C@3`).
    public var portIndex: Int
    public var portType: Int?
    public var powerState: Int?
    /// Negotiated / configured outgoing VBUS voltage, mV (`ConfiguredVoltage`).
    public var configuredVoltageMV: Int?
    /// Negotiated / configured outgoing VBUS current limit, mA (`ConfiguredCurrent`).
    public var configuredCurrentMA: Int?
    /// Negotiated USB-PD / Type-C outgoing power budget, mW (`PDPowermW`).
    public var pdPowerMW: Int?
    /// Live measured outgoing VBUS voltage, mV (`AdapterVoltage`).
    public var liveVoltageMV: Int?
    /// Live measured outgoing VBUS current, mA (`Current`).
    public var liveCurrentMA: Int?
    /// Live instantaneous outgoing power, mW (`Watts` in `PowerOutDetails`).
    public var livePowerMW: Int?
    /// Filtered outgoing power, mW (`FilteredPower`).
    public var filteredPowerMW: Int?
    /// USB wake power pool allocation, mW (`USBWakePoolPowermW`).
    public var usbWakePoolPowerMW: Int?
    /// USB sleep power pool allocation, mW (`USBSleepPoolPowermW`).
    public var usbSleepPoolPowerMW: Int?
    /// Live VCONN current supplying cable eMarker / active cable, mA (`VConnCurrent`).
    public var vconnCurrentMA: Int?
    /// VCONN current limit, mA (`VConnMaxCurrent`).
    public var vconnMaxCurrentMA: Int?
    /// Live VCONN power, mW (`VConnPower`).
    public var vconnPowerMW: Int?

    public init(portIndex: Int, portType: Int? = nil, powerState: Int? = nil,
                configuredVoltageMV: Int? = nil, configuredCurrentMA: Int? = nil, pdPowerMW: Int? = nil,
                liveVoltageMV: Int? = nil, liveCurrentMA: Int? = nil,
                livePowerMW: Int? = nil, filteredPowerMW: Int? = nil,
                usbWakePoolPowerMW: Int? = nil, usbSleepPoolPowerMW: Int? = nil,
                vconnCurrentMA: Int? = nil, vconnMaxCurrentMA: Int? = nil, vconnPowerMW: Int? = nil) {
        self.portIndex = portIndex
        self.portType = portType
        self.powerState = powerState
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
    }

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

    public static func parse(_ dict: [String: Any]?) -> PowerOutEntry? {
        guard let dict, let portIndex = PV.int(dict["PortIndex"]) else { return nil }
        return PowerOutEntry(
            portIndex: portIndex,
            portType: PV.int(dict["PortType"]),
            powerState: PV.int(dict["PowerState"]),
            configuredVoltageMV: PV.int(dict["ConfiguredVoltage"]).flatMap { $0 > 0 ? $0 : nil },
            configuredCurrentMA: PV.int(dict["ConfiguredCurrent"]).flatMap { $0 > 0 ? $0 : nil },
            pdPowerMW: PV.int(dict["PDPowermW"]).flatMap { $0 > 0 ? $0 : nil },
            liveVoltageMV: PV.int(dict["AdapterVoltage"]).flatMap { $0 > 0 ? $0 : nil },
            liveCurrentMA: PV.int(dict["Current"]).flatMap { $0 >= 0 ? $0 : nil },
            livePowerMW: PV.int(dict["Watts"]).flatMap { $0 >= 0 ? $0 : nil },
            filteredPowerMW: PV.int(dict["FilteredPower"]).flatMap { $0 >= 0 ? $0 : nil },
            usbWakePoolPowerMW: PV.int(dict["USBWakePoolPowermW"]),
            usbSleepPoolPowerMW: PV.int(dict["USBSleepPoolPowermW"]),
            vconnCurrentMA: PV.int(dict["VConnCurrent"]),
            vconnMaxCurrentMA: PV.int(dict["VConnMaxCurrent"]).flatMap { $0 > 0 ? $0 : nil },
            vconnPowerMW: PV.int(dict["VConnPower"]))
    }
}

/// Battery state parsed from the `AppleSmartBattery` IORegistry entry.
public struct BatteryInfo: Sendable, Codable, Equatable {
    public var isInstalled: Bool = true
    /// Percentage shown by macOS (can read 100% while the true charge is ~95%).
    public var displayPercent: Int?
    public var rawCurrentMAh: Int?
    public var fullChargeMAh: Int?
    public var nominalMAh: Int?
    public var designMAh: Int?
    public var cycleCount: Int?
    public var designCycleCount: Int?
    public var voltageMV: Int?
    /// Signed: negative while discharging.
    public var amperageMA: Int?
    /// Only on older macOS; macOS 27 no longer publishes battery temperature here.
    public var temperatureC: Double?
    public var isCharging: Bool?
    public var fullyCharged: Bool?
    public var externalConnected: Bool?
    public var timeToEmptyMin: Int?
    public var timeToFullMin: Int?
    public var serial: String?
    public var deviceName: String?
    public var manufacturerData: BatteryManufacturerData?
    public var bestAdapterIndex: Int?
    public var notChargingReason: Int?
    public var slowChargingReason: Int?
    public var powerDistribution: PowerDistributionInfo?
    public var chargerController: ChargerControllerInfo?
    public var telemetry: PowerTelemetry?
    public var updateTime: Date?
    public var adapter: AdapterDetails?
    public var allAdapters: [AdapterDetails] = []
    public var ports: [PortControllerEntry] = []
    public var fed: [FedEntry] = []
    /// Active outgoing USB-C power ports (`PowerOutDetails` in `AppleSmartBattery`, when Mac acts as Source).
    public var powerOut: [PowerOutEntry] = []

    public init() {}

    /// Full-charge capacity as a share of design capacity.
    public var measuredHealthPercent: Double? {
        guard let f = fullChargeMAh, let d = designMAh, d > 0 else { return nil }
        return Double(f) * 100 / Double(d)
    }

    /// Nominal (filtered) full-charge capacity as a share of design capacity.
    public var nominalHealthPercent: Double? {
        guard let n = nominalMAh, let d = designMAh, d > 0 else { return nil }
        return Double(n) * 100 / Double(d)
    }

    /// True charge level: remaining over full-charge capacity.
    public var trueChargePercent: Double? {
        guard let r = rawCurrentMAh, let f = fullChargeMAh, f > 0 else { return nil }
        return Double(r) * 100 / Double(f)
    }
}

public enum BatteryRegistryParser {
    /// Parses the property dictionary of `AppleSmartBattery`.
    /// Capacity keys moved into `BatteryData` on macOS 27; older systems keep them at the top level.
    public static func parse(_ top: [String: Any]) -> BatteryInfo {
        let data = PV.dict(top["BatteryData"]) ?? [:]
        func either(_ key: String) -> Any? { data[key] ?? top[key] }

        var b = BatteryInfo()
        b.isInstalled = PV.bool(top["BatteryInstalled"]) ?? true

        let current = PV.int(top["CurrentCapacity"]) ?? PV.int(data["CurrentCapacity"])
        let maxCap = PV.int(top["MaxCapacity"]) ?? PV.int(data["MaxCapacity"])
        if let current {
            if let maxCap, maxCap > 0, maxCap != 100 {
                b.displayPercent = Int((Double(current) * 100 / Double(maxCap)).rounded())
            } else {
                b.displayPercent = current
            }
        }
        b.rawCurrentMAh = PV.int(either("AppleRawCurrentCapacity")) ?? PV.int(data["RemainingCapacity"])
        b.fullChargeMAh = PV.int(either("AppleRawMaxCapacity")) ?? PV.int(data["FullChargeCapacity"])
            ?? maxCap.flatMap { $0 > 100 ? $0 : nil }
        b.nominalMAh = PV.int(either("NominalChargeCapacity"))
        b.designMAh = PV.int(either("DesignCapacity"))
        b.cycleCount = PV.int(top["CycleCount"]) ?? PV.int(data["CycleCount"])
        b.designCycleCount = PV.int(either("DesignCycleCount9C"))
        b.voltageMV = PV.int(top["Voltage"]) ?? PV.int(top["AppleRawBatteryVoltage"]) ?? PV.int(data["Voltage"])
        b.amperageMA = (PV.int(top["Amperage"]) ?? PV.int(top["InstantAmperage"])).map { Int(Int32(truncatingIfNeeded: $0)) }
        if let t = PV.double(top["Temperature"]) ?? PV.double(top["VirtualTemperature"]) {
            b.temperatureC = t / 100
        }
        b.isCharging = PV.bool(top["IsCharging"])
        b.fullyCharged = PV.bool(top["FullyCharged"])
        b.externalConnected = PV.bool(top["ExternalConnected"])
        b.timeToEmptyMin = validMinutes(PV.int(top["AvgTimeToEmpty"]) ?? PV.int(data["AvgTimeToEmpty"]))
        b.timeToFullMin = validMinutes(PV.int(top["AvgTimeToFull"]))
        b.serial = PV.string(top["Serial"])
        b.deviceName = PV.string(top["DeviceName"])
        b.manufacturerData = BatteryManufacturerData.parse(PV.data(top["ManufacturerData"]) ?? PV.data(data["ManufacturerData"]))
        b.bestAdapterIndex = PV.int(top["BestAdapterIndex"])

        let charger = PV.dict(top["ChargerData"]) ?? [:]
        b.notChargingReason = PV.int(charger["NotChargingReason"])
        b.slowChargingReason = PV.int(charger["SlowChargingReason"])
        b.powerDistribution = PowerDistributionInfo.parse(PV.dict(top["PowerDistribution"]))
        if !charger.isEmpty || top["ExternalChargeCapable"] != nil || top["ChargerConfiguration"] != nil {
            b.chargerController = ChargerControllerInfo(
                isCharging: PV.bool(charger["IsCharging"]),
                externalChargeCapable: PV.bool(top["ExternalChargeCapable"]),
                notChargingReason: b.notChargingReason,
                slowChargingReason: b.slowChargingReason,
                pmuConfigurationMA: PV.int(charger["PMUConfiguration"]).flatMap { $0 > 0 ? $0 : nil },
                pmuConfiguredMA: PV.int(charger["PMUConfigured"]).flatMap { $0 > 0 ? $0 : nil },
                chargerConfiguration: PV.int(top["ChargerConfiguration"]),
                timeThermallyLimitedSec: PV.int(charger["TimeChargingThermallyLimited"]))
        }

        if let t = PV.dict(top["PowerTelemetryData"]) {
            func w(_ k: String) -> Double? { PV.double(t[k]).map { $0 / 1000 } }
            b.telemetry = PowerTelemetry(systemLoadW: w("SystemLoad"),
                                         systemPowerInW: w("SystemPowerIn"),
                                         batteryPowerW: w("BatteryPower"),
                                         systemVoltageInV: w("SystemVoltageIn"),
                                         systemCurrentInA: w("SystemCurrentIn"),
                                         adapterEfficiencyLossW: w("AdapterEfficiencyLoss"))
        }
        if let ts = PV.double(top["UpdateTime"]), ts > 0 {
            b.updateTime = Date(timeIntervalSince1970: ts)
        }
        b.adapter = AdapterDetails.parse(PV.dict(top["AdapterDetails"]))
        b.allAdapters = (PV.array(top["AppleRawAdapterDetails"]) ?? []).compactMap { AdapterDetails.parse(PV.dict($0)) }

        b.ports = (PV.array(top["PortControllerInfo"]) ?? []).enumerated().compactMap { i, item in
            guard let d = PV.dict(item) else { return nil }
            return PortControllerEntry(
                index: i,
                activeRDO: UInt32(truncatingIfNeeded: PV.int(d["PortControllerActiveContractRdo"]) ?? 0),
                pdoRaw: (PV.array(d["PortControllerPortPDO"]) ?? []).compactMap { PV.int($0) },
                pdoCount: PV.int(d["PortControllerNPDOs"]) ?? 0,
                eprPDOCount: PV.int(d["PortControllerNEprPDOs"]) ?? 0,
                maxPowerMW: PV.int(d["PortControllerMaxPower"]).flatMap { $0 > 0 ? $0 : nil },
                fetStatus: PV.int(d["PortControllerFetStatus"]),
                loserReason: PV.int(d["PortControllerLoserReason"]),
                pdState: PV.int(d["PortControllerPDst"]),
                powerState: PV.int(d["PortControllerPowerState"]),
                capMismatch: PV.bool(d["PortControllerCapMismatch"]),
                fwVersion: PV.int(d["PortControllerFwVersion"]).flatMap { $0 != 0 ? $0 : nil },
                attachCount: PV.int(d["PortControllerAttachCount"]),
                detachCount: PV.int(d["PortControllerDetachCount"]),
                hardResetCount: PV.int(d["PortControllerHardResetCount"]),
                powerRoleSwapCount: PV.int(d["PortControllerPwrRoleSwapCount"]),
                dataRoleSwapCount: PV.int(d["PortControllerDataRoleSwapCount"]),
                i2cErrorCount: PV.int(d["PortControllerI2cErrCount"]),
                shortDetectCount: PV.int(d["PortControllerShortDetectCount"]),
                electionFailReason: PV.int(d["PortControllerElectionFailReason"]),
                srcTypes: PV.int(d["PortControllerSrcTypes"]),
                portMode: PV.int(d["PortControllerPortMode"]))
        }
        b.fed = (PV.array(top["FedDetails"]) ?? []).enumerated().compactMap { i, item in
            guard let d = PV.dict(item) else { return nil }
            let soc = PV.int(d["FedStateOfCharge"]).flatMap { (0...100).contains($0) ? $0 : nil }
            let rem = PV.int(d["FedRemainingCapacity"]).flatMap { (1..<65535).contains($0) ? $0 : nil }
            let des = PV.int(d["FedDesignCapacity"]).flatMap { (1..<65535).contains($0) ? $0 : nil }
            let hasPartnerBattery = (soc ?? 0) > 0 || rem != nil || des != nil
            return FedEntry(index: i,
                            vendorID: PV.int(d["FedVendorID"]).flatMap { $0 != 0 ? $0 : nil },
                            productID: PV.int(d["FedProductID"]).flatMap { $0 != 0 ? $0 : nil },
                            pdSpecRevision: PV.int(d["FedPdSpecRevision"]).flatMap { $0 != 0 ? $0 : nil },
                            externalConnected: PV.bool(d["FedExternalConnected"]),
                            dualRolePower: PV.bool(d["FedDualRolePower"]),
                            portPowerRole: PV.int(d["FedPortPowerRole"]),
                            partnerSoC: hasPartnerBattery ? soc : nil,
                            partnerRemainingMAh: hasPartnerBattery ? rem : nil,
                            partnerDesignMAh: hasPartnerBattery ? des : nil)
        }
        b.powerOut = (PV.array(top["PowerOutDetails"]) ?? []).compactMap { PowerOutEntry.parse(PV.dict($0)) }
        return b
    }

    /// The battery controller uses 65535 for "not available".
    static func validMinutes(_ value: Int?) -> Int? {
        guard let value, value > 0, value < 65535 else { return nil }
        return value
    }

    public static func rawEntries(_ top: [String: Any]) -> [RawEntry] {
        PV.flatten(top)
    }
}
