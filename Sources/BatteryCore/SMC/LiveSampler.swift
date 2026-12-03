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
