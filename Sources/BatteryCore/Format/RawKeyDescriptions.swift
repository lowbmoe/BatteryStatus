import Foundation

/// Source group for a `RawEntry`, used to disambiguate shared keys like `Current` or `Name`.
public enum RawDataSection: Sendable, Hashable {
    case smc, iopsBattery, iopsCharger, ioPort, registry, profiler
}

/// Human-readable descriptions for SMC, IOPS, `AppleSmartBattery`, and `system_profiler` raw keys.
public enum RawKeyDescriptions {
    /// Returns a short description for a raw key path (e.g. `"PSTR"`,
    /// `"ChargerData.NotChargingReason"`, or `"PortControllerInfo[0].PortControllerPowerState"`).
    public static func describe(key: String, section: RawDataSection? = nil) -> String? {
        if let section, let scoped = scopedDescriptions[section]?[key] { return scoped }
        if let exact = exactDescriptions[key] { return exact }
        let normalized = normalizeIndices(key)
        if let match = exactDescriptions[normalized] { return match }

        // Dynamic leaf patterns (e.g. PortControllerInfo[0].PortControllerIrqCntPlg).
        let leaf = normalized.split(separator: ".").last.map(String.init) ?? normalized
        if let irq = describePortControllerIRQ(leaf) { return irq }
        if let portSMC = describePortSMCKey(leaf) { return portSMC }
        if let leafMatch = leafDescriptions[leaf] { return leafMatch }
        return nil
    }

    private static func describePortSMCKey(_ key: String) -> String? {
        guard key.count == 4, key.first == "D" else { return nil }
        let chars = Array(key)
        guard let portNum = chars[1].wholeNumberValue, portNum >= 1 else { return nil }
        let suffix = String(chars[2...3])
        switch suffix {
        case "JV": return "Port #\(portNum) live outgoing VBUS voltage (V)"
        case "JI": return "Port #\(portNum) live outgoing VBUS current (A)"
        case "JG": return "Port #\(portNum) negotiated outgoing USB-PD power budget (mW)"
        case "JF": return "Port #\(portNum) USB wake bus power pool (mW)"
        case "JE": return "Port #\(portNum) USB sleep bus power pool (mW)"
        case "PR": return "Port #\(portNum) USB-PD power role (1 = Source, 0 = Sink)"
        case "pi": return "Port #\(portNum) plug-in present flag"
        default: return nil
        }
    }

    private static let scopedDescriptions: [RawDataSection: [String: String]] = [
        .iopsBattery: [
            "Current": "Battery current (mA, negative = discharging)",
            "Name": "Internal battery identifier",
            "Voltage": "Battery voltage (mV)",
        ],
        .iopsCharger: [
            "Current": "Negotiated adapter current limit (mA)",
            "Name": "Power adapter name",
            "Voltage": "Negotiated adapter voltage (mV)",
        ],
    ]

    /// Replaces `[0]`, `[12]`, etc. with `[*]` so indexed array entries share one catalog entry.
    private static func normalizeIndices(_ key: String) -> String {
        guard key.contains("[") else { return key }
        var out = ""
        out.reserveCapacity(key.count)
        var i = key.startIndex
        while i < key.endIndex {
            if key[i] == "[", let close = key[i...].firstIndex(of: "]") {
                out.append("[*]")
                i = key.index(after: close)
            } else {
                out.append(key[i])
                i = key.index(after: i)
            }
        }
        return out
    }

    private static func describePortControllerIRQ(_ leaf: String) -> String? {
        guard leaf.hasPrefix("PortControllerIrqCnt") else { return nil }
        let suffix = String(leaf.dropFirst("PortControllerIrqCnt".count))
        let detail: String? = switch suffix {
        case "Alert": "USB-PD Alert message"
        case "AppLd": "firmware application loaded"
        case "ConSrc": "source connected"
        case "HrdRst": "USB-PD Hard Reset"
        case "PdStsUpd": "USB-PD status updated"
        case "Plg": "plug attach/detach"
        case "PwrStsUpd": "power status updated"
        case "RxIdSop": "Discover Identity (SOP) received"
        case "RxRdo": "Request Data Object received"
        case "RxSnkCap": "Sink Capabilities received"
        case "RxSrcCap": "Source Capabilities received"
        case "StsUpd": "port status updated"
        case "Usb2Plg": "USB 2.0 plug event"
        case "Usb2Wak": "USB 2.0 wake event"
        case "UvdmEnum": "UVDM enumeration"
        case "UvdmStsUpd": "UVDM status updated"
        case "WakeAck": "wake acknowledged"
        case "ldcm": "liquid detection (LDCM)"
        default: nil
        }
        if let detail { return "Port controller IRQ counter: \(detail)" }
        return "Port controller interrupt counter"
    }

    private static let exactDescriptions: [String: String] = [
        // MARK: SMC (Live Sensors)
        "PSTR": "System total power draw (W)",
        "PDTR": "DC-in charger input power (W)",
        "VD0R": "DC-in charger input voltage (V)",
        "ID0R": "DC-in charger input current (A)",
        "VP0R": "System main power rail (PPBUS) voltage (V)",
        "TCHP": "Charger IC / proximity temperature (°C)",
        "CHBI": "Charger target battery charge current (mA)",
        "CHBV": "Charger target per-cell charge voltage (mV)",
        "CHIM": "Charger hardware maximum input current ceiling (mA)",
        "B0RI": "Battery gas-gauge requested charging current (mA, SBS 0x14)",
        "B0RV": "Battery gas-gauge requested charging voltage (mV, SBS 0x15)",
        "B0AP": "Battery pack power (mW, negative = discharging)",
        "B0AC": "Battery pack current (mA, negative = discharging)",
        "B0AV": "Battery pack voltage (mV)",
        "TB0T": "Battery temperature sensor 0 (°C)",
        "TB1T": "Battery temperature sensor 1 (°C)",
        "TB2T": "Battery temperature sensor 2 (°C)",
        "SBA1": "Series cell 1 voltage (V)",
        "SBA2": "Series cell 2 voltage (V)",
        "SBA3": "Series cell 3 voltage (V)",
        "SBAS": "True battery state of charge (%)",
        "SBAR": "Remaining battery capacity (mAh)",

        // MARK: IOPS Battery
        "Battery Provides Time Remaining": "Whether macOS provides time-remaining estimates",
        "Current Capacity": "Displayed battery percentage reported by IOPS",
        "DesignCycleCount": "Design cycle count reported by IOPS",
        "Max Capacity": "Scale maximum for Current Capacity (100)",
        "Is Charging": "Battery is actively charging",
        "Is Finishing Charge": "Battery is in final taper / trickle charge phase",
        "Is Charged": "Battery is fully charged",
        "Is Present": "Built-in battery is present",
        "Power Source State": "Active power source (AC Power or Battery Power)",
        "Power Source ID": "IOKit power source identifier",
        "Time to Empty": "Estimated minutes to empty (−1 = calculating)",
        "Time to Full Charge": "Estimated minutes to full charge (−1 = calculating)",
        "LPM Active": "macOS Low Power Mode is enabled",
        "Optimized Battery Charging Engaged": "Optimized Battery Charging is holding charge",
        "BatteryHealth": "Battery health rating from IOPS",
        "BatteryHealthCondition": "Battery service condition reported by IOPS",
        "Hardware Serial Number": "Battery pack serial number",
        "Transport Type": "Power source connection type (e.g. Internal)",
        "Type": "Power source category (e.g. InternalBattery)",

        // MARK: AppleSmartBattery Top-Level
        "AdapterDetails.FamilyCode": "IOKit adapter family code (e.g. 0xE000400A = USB-C PD, 0xE0024000 = AC / MagSafe)",
        "AdapterInfo": "Legacy adapter info bitfield",
        "Amperage": "Battery current (mA, negative = discharging, SMC B0AC)",
        "AppleRawAdapterDetails": "Per-port adapter detail dictionaries from SMC",
        "AppleRawBatteryVoltage": "Unfiltered battery pack voltage (mV, SMC B0AV)",
        "AppleRawExternalConnected": "Unfiltered external power detection flag",
        "AtCriticalLevel": "Battery reached critical low-charge threshold",
        "AvgTimeToEmpty": "Estimated minutes to empty (65535 = unavailable, SMC B0TE)",
        "AvgTimeToFull": "Estimated minutes to full charge (65535 = unavailable, SMC B0TF)",
        "BatteryInstalled": "Built-in battery pack detected (SMC BCF0)",
        "BatteryInvalidWakeSeconds": "Delay before trusting battery readings after wake (s)",
        "BatteryPackCount": "Number of installed battery packs",
        "BatteryShutdownReason.ShutDownTimestamp": "Unix timestamp of the last battery-related shutdown",
        "BatteryShutdownReason.ShutDownUpoReboot": "Unexpected Power Off (UPO) reboot flag",
        "BestAdapterIndex": "0-based index into AppleRawAdapterDetails of the active connected adapter (from SMC AC-W)",
        "BootPathUpdated": "Timestamp when boot power path updated",
        "BootVoltage": "Battery voltage measured at boot (mV)",
        "ChargerConfiguration": "Charger IC configuration flags (SMC CHCR)",
        "ChargerCount": "Number of charger controllers",
        "CurrentCapacity": "UI-shaped charge percentage shown by macOS (SMC BUIC)",
        "CycleCount": "Completed charge cycles (SMC B0CT)",
        "DeadBatteryBootData.ActivePayloads": "Dead-battery boot telemetry payloads",
        "DesignCycleCount9C": "Rated design cycle count (SMBus cmd 0x9C, SMC B0CU)",
        "DeviceName": "Battery gas-gauge IC model (SMBus cmd 0x21, SMC BMDN)",
        "ExternalChargeCapable": "Connected power source can charge the battery (SMC CHCC)",
        "ExternalConnected": "External power source connected (SMC CHCE)",
        "FullPathUpdated": "Timestamp when full battery telemetry path updated",
        "FullyCharged": "Battery reached full charge (SMC BSFC)",
        "GasGaugeFirmwareVersion": "Battery gas-gauge firmware version",
        "InstantAmperage": "Instantaneous battery current (mA, negative = discharging)",
        "IsCharging": "Battery is currently charging (SMC CHSC)",
        "Location": "Battery bay location index",
        "ManufacturerData": "Packed lot codes, FW/HW/cell revisions, and cell vendor string (SMBus cmd 0x23, SMC BMDA)",
        "MaxCapacity": "Scale maximum for CurrentCapacity (100, SMC B0CM)",
        "PostChargeWaitSeconds": "Wait period after charging stops before re-evaluating (s)",
        "PostDischargeWaitSeconds": "Wait period after discharging before re-evaluating (s)",
        "Serial": "Battery pack serial number (SMBus cmd 0x76, SMC BMSN)",
        "SkipperNEIgnoreAtCritical": "Critical-battery shutdown policy flag (SMC BCFW)",
        "TimeRemaining": "Estimated minutes remaining (empty or full)",
        "UpdateTime": "Unix timestamp of the last AppleSmartBattery update",
        "UserVisiblePathUpdated": "Timestamp when user-visible charge fields updated",
        "Voltage": "Battery pack voltage (mV, SMC B0AV)",
        "built-in": "Internal non-removable battery pack",

        // MARK: BatteryData.*
        "BatteryData.AbsoluteCapacity": "Absolute pack capacity (mAh, SMC B0CA)",
        "BatteryData.AppleRawCurrentCapacity": "Raw remaining charge capacity (mAh, SMC B0RM)",
        "BatteryData.AppleRawMaxCapacity": "Current measured full-charge capacity (mAh, SMC B0FC)",
        "BatteryData.AvgTimeToEmpty": "Estimated minutes to empty (65535 = unavailable, SMC B0TE)",
        "BatteryData.BatteryPower": "Battery pack power (mW, negative = discharging, SMC B0AP)",
        "BatteryData.CurrentCapacity": "UI-shaped charge percentage (SMC BUIC)",
        "BatteryData.DesignCapacity": "Factory design capacity (mAh, SMC B0DC)",
        "BatteryData.FullChargeCapacity": "Current measured full-charge capacity (mAh, SMC B0FC)",
        "BatteryData.FullyCharged": "Battery reached full charge (SMC BSFC)",
        "BatteryData.MaxCapacity": "Scale maximum for CurrentCapacity (100, SMC B0CM)",
        "BatteryData.NominalChargeCapacity": "Temperature-compensated nominal capacity used for macOS Maximum Capacity % (mAh, SMC B0NC)",
        "BatteryData.RemainingCapacity": "Raw remaining charge capacity (mAh, SMC B0RM)",
        "BatteryData.TrueRemainingCapacity": "Unshaped remaining capacity before reserve margin (mAh, SMC B0TC)",

        // MARK: ChargerData.*
        "ChargerData.IsCharging": "Charger controller active charging flag (SMC CHSC)",
        "ChargerData.NotChargingReason": "Not-charging bitmask (SMC CHNC: 0x1 full, 0x80 disconnected, 0x4000 SetBatt, 0x1000000 charge limit, 0x8000000 shipping limit)",
        "ChargerData.PMUConfiguration": "PMU input current configuration (mA, SMC CHI1)",
        "ChargerData.PMUConfigured": "Active configured PMU input current (mA, SMC CHA1)",
        "ChargerData.SlowChargingReason": "Slow-charging reason flags (SMC CHSW; 0 = normal)",
        "ChargerData.TimeChargingThermallyLimited": "Seconds spent charging under thermal limit (SMC CHTC)",

        // MARK: PowerDistribution.* (IPD / OPD)
        "PowerDistribution.IPDChargingAllowed": "Input Power Distribution: charging permitted flag (SMC CIPC)",
        "PowerDistribution.IPDInputCurrent": "Input Power Distribution: allocated input current (mA, SMC CIPI)",
        "PowerDistribution.IPDInputPower": "Input Power Distribution: allocated input power (mW, SMC CIPP)",
        "PowerDistribution.IPDInputVoltage": "Input Power Distribution: input rail voltage (mV, SMC CIPV)",
        "PowerDistribution.IPDRatio": "Input Power Distribution: input power split ratio (%, SMC CIPJ)",
        "PowerDistribution.IPDRatioOverride": "Input Power Distribution: ratio override (255 = no override, SMC CIPR)",
        "PowerDistribution.IPDWattageOverride": "Input Power Distribution: input wattage ceiling (mW, SMC CIPW)",
        "PowerDistribution.OPDDualChargerState": "Output Power Distribution: dual-charger state (SMC CHOD)",

        // MARK: PowerOutDetails[*].* (Mac as USB-C Power Source)
        "PowerOutDetails[*].PortIndex": "1-based physical USB-C port index sourcing outgoing power",
        "PowerOutDetails[*].PortType": "Outgoing power port type identifier (0 = USB-C)",
        "PowerOutDetails[*].PowerState": "Outgoing port power state",
        "PowerOutDetails[*].ConfiguredVoltage": "Negotiated / configured outgoing VBUS voltage (mV)",
        "PowerOutDetails[*].ConfiguredCurrent": "Negotiated / configured outgoing VBUS current limit (mA)",
        "PowerOutDetails[*].PDPowermW": "Negotiated USB-PD / Type-C outgoing power budget (mW)",
        "PowerOutDetails[*].AdapterVoltage": "Live measured outgoing VBUS voltage (mV)",
        "PowerOutDetails[*].Current": "Live measured outgoing VBUS current (mA)",
        "PowerOutDetails[*].Watts": "Live instantaneous outgoing VBUS power (mW)",
        "PowerOutDetails[*].FilteredPower": "Filtered outgoing VBUS power (mW)",
        "PowerOutDetails[*].AccumulatedPower": "Cumulative outgoing power telemetry accumulator",
        "PowerOutDetails[*].AccumulatorCount": "Sample count for outgoing power telemetry",
        "PowerOutDetails[*].AccumulatorErrorCount": "Outgoing power telemetry read error count",
        "PowerOutDetails[*].USBWakePoolPowermW": "USB wake bus power pool allocation (mW)",
        "PowerOutDetails[*].USBSleepPoolPowermW": "USB sleep bus power pool allocation (mW)",
        "PowerOutDetails[*].VConnCurrent": "Live VCONN rail current powering cable eMarker / active cable (mA)",
        "PowerOutDetails[*].VConnMaxCurrent": "Maximum VCONN rail current limit (mA)",
        "PowerOutDetails[*].VConnPower": "Live VCONN rail power draw (mW)",
        "PowerOutDetails[*].VConnAccumulatedPower": "Cumulative VCONN power telemetry accumulator",
        "PowerOutDetails[*].VConnAccumulatorCount": "Sample count for VCONN power telemetry",
        "PowerOutDetails[*].VConnAccumulatorErrorCount": "VCONN power telemetry read error count",
        "PowerOutDetails[*].NumLDCMCollisions": "Liquid detection (LDCM) collision counter on outgoing port",

        // MARK: FedDetails[*].* (USB-PD Partner)
        "FedDetails[*].FedDesignCapacity": "USB-PD partner battery design capacity (SMC U<p>B0)",
        "FedDetails[*].FedDualRolePower": "USB-PD partner Dual-Role Power capability (SMC D<p>Dp)",
        "FedDetails[*].FedExternalConnected": "Cached USB-PD partner Externally Powered flag (SMC D<p>Ep; persists after unplug)",
        "FedDetails[*].FedPdSpecRevision": "Negotiated USB-PD specification revision (SMC D<p>pr)",
        "FedDetails[*].FedPortPowerRole": "USB-PD port power role (SMC D<p>PR)",
        "FedDetails[*].FedProductID": "USB-PD partner Product ID (SMC D<p>Pd)",
        "FedDetails[*].FedPwrPolicySt": "USB-PD power-role policy state (SMC D<p>CX)",
        "FedDetails[*].FedRemainingCapacity": "USB-PD partner battery remaining capacity (SMC U<p>B0)",
        "FedDetails[*].FedSnkConfReason": "USB-PD sink configuration reason (SMC D<p>CY)",
        "FedDetails[*].FedSrcConfReason": "USB-PD source configuration reason (SMC D<p>CZ)",
        "FedDetails[*].FedStateOfCharge": "USB-PD partner battery state of charge (%, SMC U<p>B0)",
        "FedDetails[*].FedVendorID": "USB-PD partner Vendor ID (SMC D<p>Vd)",

        // MARK: PortControllerInfo[*].* (SMC ATP<p>, D<p>MP, D<p>IQ)
        "PortControllerInfo[*].PortControllerActiveContractRdo": "Raw 32-bit USB-PD Request Data Object (retained stale after unplug)",
        "PortControllerInfo[*].PortControllerAttachCount": "Cumulative plug-in events on this port",
        "PortControllerInfo[*].PortControllerBootFlags": "Port controller boot flags",
        "PortControllerInfo[*].PortControllerCapMismatch": "USB-PD Capability Mismatch flag (1 = sink demand exceeds source offer)",
        "PortControllerInfo[*].PortControllerDataRoleSwapCount": "Completed USB-PD Data Role Swaps",
        "PortControllerInfo[*].PortControllerDataRoleSwapFailCount": "Failed USB-PD Data Role Swaps",
        "PortControllerInfo[*].PortControllerDetachCount": "Cumulative unplug events on this port",
        "PortControllerInfo[*].PortControllerDnSt": "Downstream port status word",
        "PortControllerInfo[*].PortControllerElectionFailReason": "Power-source election failure code (0 = none)",
        "PortControllerInfo[*].PortControllerFetStatus": "Input power FET status (0 = open / off; non-zero = conducting)",
        "PortControllerInfo[*].PortControllerFwVersion": "USB-C port controller (Ace/HPM) packed firmware version",
        "PortControllerInfo[*].PortControllerHardResetCount": "Cumulative USB-PD Hard Resets",
        "PortControllerInfo[*].PortControllerHvEnRecoveryCount": "High-voltage enable recovery events",
        "PortControllerInfo[*].PortControllerI2cErrCount": "Cumulative I2C communication errors",
        "PortControllerInfo[*].PortControllerInpFetEnFailCount": "Input FET enable failure count",
        "PortControllerInfo[*].PortControllerLoserReason": "0 = elected active power port; non-zero = not selected",
        "PortControllerInfo[*].PortControllerMaxPower": "Active negotiated port power budget (mW, SMC D<p>MP)",
        "PortControllerInfo[*].PortControllerNEprPDOs": "Count of EPR PDOs in slots 7–12",
        "PortControllerInfo[*].PortControllerNPDOs": "Count of standard SPR Fixed PDOs",
        "PortControllerInfo[*].PortControllerPDst": "USB-PD policy engine state (0 = inactive)",
        "PortControllerInfo[*].PortControllerPortMode": "Port controller operating mode",
        "PortControllerInfo[*].PortControllerPortPDO": "13-slot raw USB-PD Source Capabilities array (slots 0–6 SPR, 7–12 EPR)",
        "PortControllerInfo[*].PortControllerPowerState": "Port controller power state (255 = not reported)",
        "PortControllerInfo[*].PortControllerPwrRoleSwapCount": "Completed USB-PD Power Role Swaps",
        "PortControllerInfo[*].PortControllerPwrRoleSwapFailCount": "Failed USB-PD Power Role Swaps",
        "PortControllerInfo[*].PortControllerShortDetectCount": "Short-circuit detection events",
        "PortControllerInfo[*].PortControllerSrcTypes": "Detected power source types bitmask (bit 0 = USB-PD, bit 1 = BrickID, bit 2 = Type-C Rp)",
        "PortControllerInfo[*].PortControllerSrdoCount": "Source RDO command count",
        "PortControllerInfo[*].PortControllerSrdoRejectCount": "Rejected Source RDO count",
        "PortControllerInfo[*].PortControllerSrdoRetryCount": "Retried Source RDO count",
        "PortControllerInfo[*].PortControllerSrdyCount": "Source Ready (PS_RDY) count",
        "PortControllerInfo[*].PortControllerSrdyRejectCount": "Rejected Source Ready count",
        "PortControllerInfo[*].PortControllerStuckCmdCount": "Stuck port-controller command count",
        "PortControllerInfo[*].PortControllerSurpriseAckCount": "Unexpected I2C/PD ACK count",
        "PortControllerInfo[*].PortControllerSurpriseNackCount": "Unexpected I2C/PD NACK count",
        "PortControllerInfo[*].PortControllerUvdmStatus": "Unstructured VDM enumeration status",
        "PortControllerInfo[*].PortControllerVdoFailCount": "Vendor Defined Object (VDO) failure count",
        "PortControllerInfo[*].PortControllerWakeFailCount": "Port controller wake failure count",

        // MARK: PowerTelemetryData.* (~1 min controller telemetry)
        "PowerTelemetryData.AccumSystemEffectiveTotalLoad": "Accumulated effective total system load",
        "PowerTelemetryData.AccumSystemEffectiveTotalLoadCount": "Sample count for accumulated effective system load",
        "PowerTelemetryData.AccumulatedAdapterEfficiencyLoss": "Accumulated adapter/DC-DC conversion loss",
        "PowerTelemetryData.AccumulatedBatteryDischarge": "Accumulated battery discharge energy",
        "PowerTelemetryData.AccumulatedBatteryPower": "Accumulated battery power sum",
        "PowerTelemetryData.AccumulatedSystemEnergyConsumed": "Accumulated system energy consumed",
        "PowerTelemetryData.AccumulatedSystemLoad": "Accumulated system load sum",
        "PowerTelemetryData.AccumulatedSystemPowerIn": "Accumulated charger input power sum",
        "PowerTelemetryData.AccumulatedWallEnergyEstimate": "Accumulated estimated wall energy draw",
        "PowerTelemetryData.AdapterEfficiencyLoss": "Average adapter / DC-DC conversion loss (mW)",
        "PowerTelemetryData.AdapterEfficiencyLossAccumulatorCount": "Sample count for adapter efficiency loss",
        "PowerTelemetryData.BatteryDischargeAccumulatorCount": "Sample count for battery discharge",
        "PowerTelemetryData.BatteryPower": "Average battery power (mW, negative = discharging)",
        "PowerTelemetryData.BatteryPowerAccumulatorCount": "Sample count for battery power",
        "PowerTelemetryData.PowerTelemetryErrorCount": "Power telemetry sampling error count",
        "PowerTelemetryData.SystemCurrentIn": "Average charger input current (mA)",
        "PowerTelemetryData.SystemEffectiveTotalLoad": "Effective total system power load (mW)",
        "PowerTelemetryData.SystemEnergyConsumed": "System energy consumed over the telemetry interval",
        "PowerTelemetryData.SystemLoad": "Average total system power draw (mW, ~1 min updates)",
        "PowerTelemetryData.SystemLoadAccumulatorCount": "Sample count for system load",
        "PowerTelemetryData.SystemPowerIn": "Average charger input power (mW, ~1 min updates)",
        "PowerTelemetryData.SystemPowerInAccumulatorCount": "Sample count for charger input power",
        "PowerTelemetryData.SystemVoltageIn": "Average charger input voltage (mV)",
        "PowerTelemetryData.WallEnergyEstimate": "Estimated wall power/energy draw including adapter loss",

        // MARK: system_profiler Charger Fields
        "sppower_battery_charger_connected": "External charger connected (system_profiler)",
        "sppower_battery_is_charging": "Battery currently charging (system_profiler)",
        "sppower_ac_charger_watts": "Charger rated wattage (W)",
        "sppower_ac_charger_name": "Charger product name",
        "sppower_ac_charger_manufacturer": "Charger manufacturer",
        "sppower_ac_charger_serial_number": "Charger serial number",
        "sppower_ac_charger_ID": "Charger product/adapter ID",
        "sppower_ac_charger_family": "IOKit adapter family code",
        "sppower_ac_charger_firmware_version": "Charger firmware version",
        "sppower_ac_charger_hardware_version": "Charger hardware revision",
    ]

    /// Fallback descriptions matched by leaf key name (shared across IOPS Charger and AdapterDetails).
    private static let leafDescriptions: [String: String] = [
        "AdapterID": "Adapter product identifier",
        "AdapterPowerTier": "SMC adapter power tier classification",
        "AdapterVoltage": "Negotiated adapter voltage (mV)",
        "Current": "Negotiated adapter current limit (mA)",
        "Description": "Adapter type description reported by SMC",
        "FamilyCode": "IOKit adapter family code (e.g. 0xE000400A = USB-C PD, 0xE0024000 = AC / MagSafe)",
        "FwVersion": "Adapter firmware version",
        "HwVersion": "Adapter hardware version",
        "IsWireless": "Whether the power adapter uses wireless/inductive charging",
        "Manufacturer": "Adapter manufacturer name",
        "Model": "Adapter model identifier",
        "Name": "Adapter product name",
        "PMUConfiguration": "PMU input current configuration (mA, SMC CHI1)",
        "SerialNumber": "Adapter serial number",
        "SerialString": "Adapter serial number",
        "UsbHvcHvcIndex": "0-based active index in UsbHvcMenu",
        "UsbHvcMenu": "USB High-Voltage Charging voltage/current profiles",
        "Watts": "Adapter rated power (W)",
        // IOPort leaf keys
        "ConnectionActive": "Physical port currently has an active connection",
        "HPM_RID": "Parent AppleHPMDevice controller ID",
        "PlugOrientation": "USB-C connector CC orientation (CC1 or CC2)",
        "ActiveCable": "Connected cable contains active electronics / redriver",
        "OpticalCable": "Connected cable uses optical signaling",
        "FWVersion": "USB-C port controller firmware version",
        "ConnectionCount": "Cumulative connection events on this physical port",
        "PlugEventCount": "Cumulative plug attach/detach events on this physical port",
        "OvercurrentCount": "Cumulative overcurrent protection events on this port",
        "VendorID": "USB-PD Discover Identity Vendor ID (SOP / SOP' cable eMarker)",
        "ProductID": "USB-PD Discover Identity Product ID (SOP / SOP' cable eMarker)",
        "bcdDevice": "USB-PD device release number (SOP / SOP' Product VDO)",
        "SpecRevision": "USB-PD specification revision reported by IOPort",
        "ProductType": "USB-PD cable eMarker product type (Passive / Active Cable)",
        "Cable": "Decoded USB-PD SOP' cable eMarker capabilities (current, voltage, speed, length)",
        "VDOs": "Raw 32-bit USB-PD Discover Identity Vendor Defined Objects (SOP / SOP' / SOP'')",
        "Product": "Connected USB device product name (IOPort USB2/USB3)",
        "Speed": "Negotiated USB link generation and data rate",
        "StatusReg": "Raw 32-bit Ace/HPM port Status Register (plug, orientation, power/data/VCONN roles)",
        "DataStatusReg": "Raw Ace/HPM port Data Status Register",
    ]
}

extension RawEntry {
    /// Short human-readable explanation of `key`, when known.
    public var descriptionText: String? {
        RawKeyDescriptions.describe(key: key)
    }

    /// Short human-readable explanation of `key` within a specific raw-data section.
    public func descriptionText(in section: RawDataSection) -> String? {
        RawKeyDescriptions.describe(key: key, section: section)
    }
}
