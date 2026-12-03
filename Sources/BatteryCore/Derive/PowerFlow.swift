import Foundation

public enum PowerState: String, Sendable, Codable {
    /// External power connected and the battery is taking charge.
    case charging
    /// External power connected, battery neither charging nor discharging (full, or charging paused).
    case acIdle
    /// External power connected but the battery is still discharging: the charger cannot keep up.
    case batteryAssist
    /// Running on battery.
    case onBattery
    case unknown
}

/// Where the watts go right now.
public struct PowerFlow: Sendable, Codable, Equatable {
    public var state: PowerState
    public var systemW: Double?
    public var adapterW: Double?
    /// Signed: positive charging, negative discharging.
    public var batteryW: Double?

    /// Battery power counted as idle below this magnitude, in watts.
    public static let idleThresholdW = 0.5

    public init(state: PowerState, systemW: Double?, adapterW: Double?, batteryW: Double?) {
        self.state = state
        self.systemW = systemW
        self.adapterW = adapterW
        self.batteryW = batteryW
    }

    public var chargeW: Double { max(batteryW ?? 0, 0) }
    public var dischargeW: Double { max(-(batteryW ?? 0), 0) }

    /// Energy balance residual: adapter input − system load − battery charge (signed).
    /// Covers conversion loss plus sampling skew; only meaningful with external power.
    public var otherW: Double? {
        guard state != .onBattery, state != .unknown,
              let a = adapterW, let s = systemW, let b = batteryW else { return nil }
        return a - s - b
    }

    /// Non-negative conversion loss / balance residual (clamps small negative sensor skew to 0).
    public var lossW: Double? {
        otherW.map { max($0, 0) }
    }

    /// Live conversion efficiency `(systemW + chargeW) / adapterW` as a percentage (0–100%),
    /// when external power is supplying a measurable input (> 1 W).
    public var efficiencyPercent: Double? {
        guard state == .charging || state == .acIdle,
              let a = adapterW, a > 1,
              let s = systemW else { return nil }
        let useful = max(s, 0) + chargeW
        return min(max(useful / a * 100, 0), 100)
    }

    /// - Parameter connected: whether external power is connected; nil when unknown,
    ///   in which case a measurable adapter input counts as connected.
    public static func derive(systemW: Double?, adapterW: Double?, batteryW: Double?, connected: Bool?) -> PowerFlow {
        let isConnected = connected ?? ((adapterW ?? 0) > 1)
        let state: PowerState
        if isConnected {
            if let b = batteryW {
                if b > idleThresholdW { state = .charging }
                else if b < -idleThresholdW { state = .batteryAssist }
                else { state = .acIdle }
            } else {
                state = .acIdle
            }
        } else if connected == false || batteryW != nil {
            state = .onBattery
        } else {
            state = .unknown
        }
        return PowerFlow(state: state, systemW: systemW, adapterW: isConnected ? adapterW : nil, batteryW: batteryW)
    }
}

public enum PowerMath {
    /// Minutes until empty at `powerW` draw, from the energy left in the battery.
    public static func minutesToEmpty(remainingWh: Double?, dischargeW: Double) -> Int? {
        guard let wh = remainingWh, wh > 0, dischargeW >= PowerFlow.idleThresholdW else { return nil }
        return Int((wh / dischargeW * 60).rounded())
    }

    /// Minutes until full at `chargeW`, from the capacity still missing.
    public static func minutesToFull(remainingMAh: Double?, fullMAh: Double?, voltageV: Double?, chargeW: Double) -> Int? {
        guard let r = remainingMAh, let f = fullMAh, let v = voltageV, v > 0, f > r,
              chargeW >= PowerFlow.idleThresholdW else { return nil }
        let missingWh = (f - r) * v / 1000
        return Int((missingWh / chargeW * 60).rounded())
    }
}
