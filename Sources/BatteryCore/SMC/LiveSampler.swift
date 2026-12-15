import Foundation

/// SMC keys this tool reads. Verified on MacBookPro18,3 (M1 Pro), macOS 27.2.1.
public enum SMCKey {
    /// System total power, W (flt).
    public static let systemPower = "PSTR"
    /// DC-in (charger) power, W (flt).
    public static let adapterPower = "PDTR"
    /// DC-in voltage, V (flt).
    public static let adapterVoltage = "VD0R"
    /// DC-in current, A (flt).
    public static let adapterCurrent = "ID0R"
    /// Main system bus (`PPBUS`) voltage, V (flt).
    public static let mainBusVoltage = "VP0R"
    /// Charger proximity / IC temperature, °C (flt).
    public static let chargerTemp = "TCHP"
    /// Charger target battery charge current, mA (ui32).
    public static let chargerTargetCurrent = "CHBI"
    /// Charger target per-cell charge voltage, mV (ui32).
    public static let chargerTargetVoltage = "CHBV"
    /// Charger hardware maximum input current, mA (ui32).
    public static let chargerMaxInputCurrent = "CHIM"
    /// Battery gas-gauge requested charging current, mA (ui16).
    public static let gaugeRequestedCurrent = "B0RI"
    /// Battery gas-gauge requested charging voltage, mV (ui16).
    public static let gaugeRequestedVoltage = "B0RV"
    /// Battery power, mW (si32), negative while discharging.
    public static let batteryPower = "B0AP"
    /// Battery current, mA (si16), negative while discharging.
    public static let batteryCurrent = "B0AC"
    /// Battery voltage, mV (ui16).
    public static let batteryVoltage = "B0AV"
    /// Battery temperature sensors, °C (flt).
    public static let batteryTemps = ["TB0T", "TB1T", "TB2T"]
    /// Series cell voltages, V (flt).
    public static let cellVoltages = ["SBA1", "SBA2", "SBA3"]
    /// True state of charge, % (flt).
    public static let stateOfCharge = "SBAS"
    /// Remaining capacity, mAh (flt).
    public static let remainingCapacity = "SBAR"

    public static var all: [String] {
        [systemPower, adapterPower, adapterVoltage, adapterCurrent, mainBusVoltage, chargerTemp,
         chargerTargetCurrent, chargerTargetVoltage, chargerMaxInputCurrent,
         gaugeRequestedCurrent, gaugeRequestedVoltage,
         batteryPower, batteryCurrent, batteryVoltage] + batteryTemps + cellVoltages + [stateOfCharge, remainingCapacity]
    }
}

/// Per-port SMC adapter source-option readings (`D<p>Rp` Type-C Rp current & `D<p>BI` BrickID current).
public struct PortSMCOptions: Sendable, Codable, Equatable {
    public var portIndex: Int
    /// USB-C Type-C Rp advertised current, mA (`D<p>Rp`).
    public var typeCRpCurrentMA: Int?
    /// BrickID fallback current, mA (`D<p>BI`).
    public var brickIDCurrentMA: Int?

    public init(portIndex: Int, typeCRpCurrentMA: Int? = nil, brickIDCurrentMA: Int? = nil) {
        self.portIndex = portIndex
        self.typeCRpCurrentMA = typeCRpCurrentMA
        self.brickIDCurrentMA = brickIDCurrentMA
    }
}

/// Real-time 1 Hz per-port USB-C outgoing power reading from AppleSMC
/// (`D<p>JV`, `D<p>JI`, `D<p>JG`, `D<p>JF`, `D<p>JE`, `D<p>PR`, `D<p>pi`).
public struct LivePortPowerOut: Sendable, Codable, Equatable {
    /// 0-based controller index (`p = controllerIndex + 1` in SMC keys).
    public var controllerIndex: Int
    /// Live plug-in flag (`D<p>pi`).
    public var isPluggedIn: Bool
    /// Live port power role (`D<p>PR`: `1` = Source, `0` = Sink/Idle).
    public var isSource: Bool
    /// Live outgoing VBUS voltage, mV (`D<p>JV` in V × 1000).
    public var liveVoltageMV: Int?
    /// Live outgoing VBUS current, mA (`D<p>JI` in A × 1000).
    public var liveCurrentMA: Int?
    /// Live instantaneous outgoing power, mW (`D<p>JV × D<p>JI × 1000`).
    public var livePowerMW: Int?
    /// Live negotiated outgoing USB-PD power budget, mW (`D<p>JG`).
    public var pdPowerMW: Int?
    /// Live USB wake bus power pool, mW (`D<p>JF`).
    public var usbWakePoolPowerMW: Int?
    /// Live USB sleep bus power pool, mW (`D<p>JE`).
    public var usbSleepPoolPowerMW: Int?

    public init(controllerIndex: Int, isPluggedIn: Bool, isSource: Bool,
                liveVoltageMV: Int? = nil, liveCurrentMA: Int? = nil, livePowerMW: Int? = nil,
                pdPowerMW: Int? = nil, usbWakePoolPowerMW: Int? = nil, usbSleepPoolPowerMW: Int? = nil) {
        self.controllerIndex = controllerIndex
        self.isPluggedIn = isPluggedIn
        self.isSource = isSource
        self.liveVoltageMV = liveVoltageMV
        self.liveCurrentMA = liveCurrentMA
        self.livePowerMW = livePowerMW
        self.pdPowerMW = pdPowerMW
        self.usbWakePoolPowerMW = usbWakePoolPowerMW
        self.usbSleepPoolPowerMW = usbSleepPoolPowerMW
    }

    /// 1-based physical port index matching `PowerOutDetails.PortIndex`.
    public var portIndex: Int { controllerIndex + 1 }

    /// Whether SMC currently observes active outgoing power sourcing on this port.
    public var isActiveSource: Bool {
        isSource || (isPluggedIn && (liveVoltageMV ?? 0) >= 1000 && (pdPowerMW ?? 0) > 0)
    }
}

/// Reads one `LiveSample` from the SMC.
public final class LiveSampler {
    private let smc: SMCClient?

    public init(smc: SMCClient? = SMCClient()) {
        self.smc = smc
    }

    public var isAvailable: Bool { smc != nil }

    /// nil when the SMC is unavailable or exposes none of the power keys.
    public func sample(at time: Date = Date()) -> LiveSample? {
        guard let smc else { return nil }
        func d(_ key: String) -> Double? { smc.double(key) }

        let sample = LiveSample(
            time: time,
            systemW: d(SMCKey.systemPower),
            adapterW: d(SMCKey.adapterPower).map { max($0, 0) },
            adapterV: d(SMCKey.adapterVoltage),
            adapterA: d(SMCKey.adapterCurrent),
            batteryW: d(SMCKey.batteryPower).map { $0 / 1000 },
            batteryV: d(SMCKey.batteryVoltage).map { $0 / 1000 },
            batteryA: d(SMCKey.batteryCurrent).map { $0 / 1000 },
            batteryTempsC: SMCKey.batteryTemps.compactMap(d).filter { (-20.0...100.0).contains($0) && $0 != 0 },
            cellVoltages: SMCKey.cellVoltages.compactMap(d).filter { (2.0...5.0).contains($0) },
            stateOfChargePercent: d(SMCKey.stateOfCharge).flatMap { (0.0...100.0).contains($0) ? $0 : nil },
            remainingMAh: d(SMCKey.remainingCapacity).flatMap { $0 > 0 ? $0 : nil },
            chargerTempC: d(SMCKey.chargerTemp).flatMap { (-20.0...130.0).contains($0) && $0 != 0 ? $0 : nil },
            mainBusVoltageV: d(SMCKey.mainBusVoltage).flatMap { (5.0...25.0).contains($0) ? $0 : nil },
            chargerTargetCurrentA: d(SMCKey.chargerTargetCurrent).flatMap { $0 > 0 ? $0 / 1000 : nil },
            chargerTargetCellVoltageV: d(SMCKey.chargerTargetVoltage).flatMap { (2500.0...5000.0).contains($0) ? $0 / 1000 : nil },
            chargerMaxInputCurrentA: d(SMCKey.chargerMaxInputCurrent).flatMap { $0 > 0 ? $0 / 1000 : nil },
            gaugeRequestedCurrentA: d(SMCKey.gaugeRequestedCurrent).flatMap { $0 > 0 ? $0 / 1000 : nil },
            gaugeRequestedVoltageV: d(SMCKey.gaugeRequestedVoltage).flatMap { (5000.0...25000.0).contains($0) ? $0 / 1000 : nil },
            isLive: true)
        guard sample.systemW != nil || sample.batteryW != nil else { return nil }
        return sample
    }

    /// Reads per-port SMC fallback source options (`D<p>Rp`, `D<p>BI`) for 0-based `portIndex` (`p = portIndex + 1`).
    public func portOptions(forPortIndex portIndex: Int) -> PortSMCOptions? {
        guard let smc, portIndex >= 0, portIndex < 9 else { return nil }
        let p = portIndex + 1
        let rp = smc.double("D\(p)Rp").flatMap { $0 > 0 ? Int($0.rounded()) : nil }
        let bi = smc.double("D\(p)BI").flatMap { $0 > 0 ? Int($0.rounded()) : nil }
        guard rp != nil || bi != nil else { return nil }
        return PortSMCOptions(portIndex: portIndex, typeCRpCurrentMA: rp, brickIDCurrentMA: bi)
    }

    /// Samples live 1 Hz per-port USB-C outgoing power telemetry from AppleSMC (`D<p>JV`, `D<p>JI`,
    /// `D<p>JG`, `D<p>JF`, `D<p>JE`, `D<p>PR`, `D<p>pi`) across `0..<portCount`.
    public func livePowerOut(portCount: Int) -> [LivePortPowerOut] {
        guard let smc, portCount > 0 else { return [] }
        let limit = min(portCount, 9)
        var out: [LivePortPowerOut] = []
        out.reserveCapacity(limit)
        for idx in 0..<limit {
            let p = idx + 1
            let vRaw = smc.double("D\(p)JV")
            let iRaw = smc.double("D\(p)JI")
            let prRaw = smc.double("D\(p)PR")
            let piRaw = smc.double("D\(p)pi")
            // Skip ports/machines that don't expose Apple Silicon D<p>J* port telemetry.
            guard vRaw != nil || iRaw != nil || prRaw != nil || piRaw != nil else { continue }

            let isPlugged = (piRaw ?? 0) > 0.5
            let isSource = (prRaw ?? 0) > 0.5
            let vV = vRaw.flatMap { (0.5...55.0).contains($0) ? $0 : nil }
            let iA = iRaw.flatMap { (0.0...10.0).contains($0) ? $0 : nil }
            let vMV = vV.map { Int(($0 * 1000).rounded()) }
            let iMA = iA.map { Int(($0 * 1000).rounded()) }
            let pMW: Int? = if let vV, let iA {
                Int((vV * iA * 1000).rounded())
            } else {
                nil
            }
            let pdMW = smc.double("D\(p)JG").flatMap { $0 > 0 ? Int($0.rounded()) : nil }
            let wakeMW = smc.double("D\(p)JF").flatMap { $0 >= 0 ? Int($0.rounded()) : nil }
            let sleepMW = smc.double("D\(p)JE").flatMap { $0 >= 0 ? Int($0.rounded()) : nil }
            out.append(LivePortPowerOut(
                controllerIndex: idx,
                isPluggedIn: isPlugged,
                isSource: isSource,
                liveVoltageMV: vMV,
                liveCurrentMA: iMA,
                livePowerMW: pMW,
                pdPowerMW: pdMW,
                usbWakePoolPowerMW: wakeMW,
                usbSleepPoolPowerMW: sleepMW))
        }
        return out
    }

    /// Values of every key this tool reads, for the raw-data view.
    public func rawEntries() -> [RawEntry] {
        guard let smc else { return [] }
        return SMCKey.all.map { key in
            guard let v = smc.read(key) else { return RawEntry(key: key, value: "(none)") }
            let number = v.doubleValue().map { String(format: "%.3f", $0) } ?? "?"
            return RawEntry(key: key, value: "\(number)  [\(v.type.trimmingCharacters(in: .whitespaces)) \(v.hexString)]")
        }
    }
}
