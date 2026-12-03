import Foundation

/// One reading of the fast-changing values. All power in watts; battery power is
/// positive while charging and negative while discharging.
public struct LiveSample: Sendable, Codable, Equatable {
    public var time: Date
    public var systemW: Double?
    public var adapterW: Double?
    public var adapterV: Double?
    public var adapterA: Double?
    public var batteryW: Double?
    public var batteryV: Double?
    public var batteryA: Double?
    public var batteryTempsC: [Double]
    public var cellVoltages: [Double]
    /// True state of charge (the UI percentage can read 100% while this is ~95%).
    public var stateOfChargePercent: Double?
    public var remainingMAh: Double?
    /// Charger IC / proximity temperature, °C (`TCHP`).
    public var chargerTempC: Double?
    /// System main power rail (`PPBUS`) voltage, V (`VP0R`).
    public var mainBusVoltageV: Double?
    /// Charger controller target battery charge current, A (`CHBI`).
    public var chargerTargetCurrentA: Double?
    /// Charger controller target per-cell charge voltage, V (`CHBV`).
    public var chargerTargetCellVoltageV: Double?
    /// Charger hardware maximum input current ceiling, A (`CHIM`).
    public var chargerMaxInputCurrentA: Double?
    /// Battery gas-gauge requested charging current, A (`B0RI`).
    public var gaugeRequestedCurrentA: Double?
    /// Battery gas-gauge requested charging voltage, V (`B0RV`).
    public var gaugeRequestedVoltageV: Double?
    /// False when values come from the battery controller's slow (≈1 min) telemetry.
    public var isLive: Bool

    public init(time: Date, systemW: Double? = nil, adapterW: Double? = nil, adapterV: Double? = nil,
                adapterA: Double? = nil, batteryW: Double? = nil, batteryV: Double? = nil, batteryA: Double? = nil,
                batteryTempsC: [Double] = [], cellVoltages: [Double] = [], stateOfChargePercent: Double? = nil,
                remainingMAh: Double? = nil, chargerTempC: Double? = nil, mainBusVoltageV: Double? = nil,
                chargerTargetCurrentA: Double? = nil, chargerTargetCellVoltageV: Double? = nil,
                chargerMaxInputCurrentA: Double? = nil, gaugeRequestedCurrentA: Double? = nil,
                gaugeRequestedVoltageV: Double? = nil, isLive: Bool) {
        self.time = time
        self.systemW = systemW
        self.adapterW = adapterW
        self.adapterV = adapterV
        self.adapterA = adapterA
        self.batteryW = batteryW
        self.batteryV = batteryV
        self.batteryA = batteryA
        self.batteryTempsC = batteryTempsC
        self.cellVoltages = cellVoltages
        self.stateOfChargePercent = stateOfChargePercent
        self.remainingMAh = remainingMAh
        self.chargerTempC = chargerTempC
        self.mainBusVoltageV = mainBusVoltageV
        self.chargerTargetCurrentA = chargerTargetCurrentA
        self.chargerTargetCellVoltageV = chargerTargetCellVoltageV
        self.chargerMaxInputCurrentA = chargerMaxInputCurrentA
        self.gaugeRequestedCurrentA = gaugeRequestedCurrentA
        self.gaugeRequestedVoltageV = gaugeRequestedVoltageV
        self.isLive = isLive
    }

    public var maxTempC: Double? { batteryTempsC.max() }

    /// Spread between the highest and lowest cell voltage, in millivolts.
    public var cellImbalanceMV: Double? {
        guard cellVoltages.count >= 2, let hi = cellVoltages.max(), let lo = cellVoltages.min() else { return nil }
        return (hi - lo) * 1000
    }

    /// Approximate energy left, from remaining capacity and present voltage.
    public var remainingWh: Double? {
        guard let mAh = remainingMAh, let v = batteryV, v > 0 else { return nil }
        return mAh * v / 1000
    }

    /// Values derived from the battery controller's slow telemetry, used when the SMC is unavailable.
    public static func fallback(from battery: BatteryInfo, time: Date) -> LiveSample {
        let t = battery.telemetry
        let v = battery.voltageMV.map { Double($0) / 1000 }
        let a = battery.amperageMA.map { Double($0) / 1000 }
        let batteryW = t?.batteryPowerW ?? {
            guard let v, let a else { return nil }
            return v * a
        }()
        return LiveSample(time: time,
                          systemW: t?.systemLoadW,
                          adapterW: t?.systemPowerInW,
                          adapterV: t?.systemVoltageInV,
                          adapterA: t?.systemCurrentInA,
                          batteryW: batteryW,
                          batteryV: v,
                          batteryA: a,
                          batteryTempsC: battery.temperatureC.map { [$0] } ?? [],
                          cellVoltages: [],
                          stateOfChargePercent: battery.trueChargePercent,
                          remainingMAh: battery.rawCurrentMAh.map(Double.init),
                          isLive: false)
    }

    /// Fills fields this sample lacks from another (typically the slow fallback).
    public func filled(from other: LiveSample) -> LiveSample {
        var s = self
        s.systemW = s.systemW ?? other.systemW
        s.adapterW = s.adapterW ?? other.adapterW
        s.adapterV = s.adapterV ?? other.adapterV
        s.adapterA = s.adapterA ?? other.adapterA
        s.batteryW = s.batteryW ?? other.batteryW
        s.batteryV = s.batteryV ?? other.batteryV
        s.batteryA = s.batteryA ?? other.batteryA
        if s.batteryTempsC.isEmpty { s.batteryTempsC = other.batteryTempsC }
        if s.cellVoltages.isEmpty { s.cellVoltages = other.cellVoltages }
        s.stateOfChargePercent = s.stateOfChargePercent ?? other.stateOfChargePercent
        s.remainingMAh = s.remainingMAh ?? other.remainingMAh
        s.chargerTempC = s.chargerTempC ?? other.chargerTempC
        s.mainBusVoltageV = s.mainBusVoltageV ?? other.mainBusVoltageV
        s.chargerTargetCurrentA = s.chargerTargetCurrentA ?? other.chargerTargetCurrentA
        s.chargerTargetCellVoltageV = s.chargerTargetCellVoltageV ?? other.chargerTargetCellVoltageV
        s.chargerMaxInputCurrentA = s.chargerMaxInputCurrentA ?? other.chargerMaxInputCurrentA
        s.gaugeRequestedCurrentA = s.gaugeRequestedCurrentA ?? other.gaugeRequestedCurrentA
        s.gaugeRequestedVoltageV = s.gaugeRequestedVoltageV ?? other.gaugeRequestedVoltageV
        return s
    }

    /// Field-wise average of several samples (used for the smoothed display values).
    public static func average(_ samples: [LiveSample]) -> LiveSample? {
        guard let last = samples.last else { return nil }
        func avg(_ get: (LiveSample) -> Double?) -> Double? {
            let values = samples.compactMap(get)
            return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        var s = last
        s.systemW = avg(\.systemW)
        s.adapterW = avg(\.adapterW)
        s.adapterV = avg(\.adapterV)
        s.adapterA = avg(\.adapterA)
        s.batteryW = avg(\.batteryW)
        s.batteryV = avg(\.batteryV)
        s.batteryA = avg(\.batteryA)
        s.chargerTempC = avg(\.chargerTempC)
        s.mainBusVoltageV = avg(\.mainBusVoltageV)
        return s
    }
}
