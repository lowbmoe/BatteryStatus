import Foundation

/// Statistics since the charger was plugged in.
public struct ChargeSession: Sendable, Equatable, Codable {
    public var start: Date
    public var peakInputW: Double = 0
    public var peakCurrentA: Double?
    public var peakVoltageV: Double?
    public var minVoltageV: Double?
    public var energyIntoBatteryWh: Double = 0
    public var energyFromAdapterWh: Double = 0
    private var inputWSum: Double = 0
    private var inputSamples: Int = 0

    public init(start: Date) {
        self.start = start
    }

    public var averageInputW: Double? {
        inputSamples > 0 ? inputWSum / Double(inputSamples) : nil
    }

    public func durationMinutes(at now: Date) -> Int {
        max(0, Int(now.timeIntervalSince(start) / 60))
    }

    /// Adds one sample. `dt` is the time since the previous sample; gaps longer than
    /// 10 s (sleep, stalls) are not integrated.
    public mutating func add(adapterW: Double?, batteryW: Double?, dt: TimeInterval,
                             adapterV: Double? = nil, adapterA: Double? = nil) {
        if let a = adapterW {
            peakInputW = max(peakInputW, a)
            inputWSum += a
            inputSamples += 1
            if a > 0, dt > 0, dt <= 10 {
                energyFromAdapterWh += a * dt / 3600
            }
        }
        if let v = adapterV, v > 1 {
            peakVoltageV = peakVoltageV.map { max($0, v) } ?? v
            minVoltageV = minVoltageV.map { min($0, v) } ?? v
        }
        if let i = adapterA, i > 0 {
            peakCurrentA = peakCurrentA.map { max($0, i) } ?? i
        }
        if let b = batteryW, b > 0, dt > 0, dt <= 10 {
            energyIntoBatteryWh += b * dt / 3600
        }
    }
}

/// One point of the power history chart.
public struct HistoryPoint: Sendable, Equatable, Identifiable {
    public var time: Date
    public var systemW: Double?
    public var adapterW: Double?
    public var batteryW: Double?

    public var id: Date { time }

    public init(time: Date, systemW: Double?, adapterW: Double?, batteryW: Double?) {
        self.time = time
        self.systemW = systemW
        self.adapterW = adapterW
        self.batteryW = batteryW
    }
}

extension PowerMath {
    /// Time estimate from the average battery power over `points` (typically the last 60 s):
    /// minutes to empty while discharging, minutes to full while charging.
    public static func averagedEstimateMin(points: [HistoryPoint], live: LiveSample?, battery: BatteryInfo?) -> Int? {
        let values = points.compactMap(\.batteryW)
        guard values.count >= 5 else { return nil }
        let avg = values.reduce(0, +) / Double(values.count)
        if avg < -PowerFlow.idleThresholdW {
            let wh = live?.remainingWh ?? {
                guard let mAh = battery?.rawCurrentMAh, let mv = battery?.voltageMV else { return nil }
                return Double(mAh) * Double(mv) / 1_000_000
            }()
            return minutesToEmpty(remainingWh: wh, dischargeW: -avg)
        }
        if avg > PowerFlow.idleThresholdW {
            return minutesToFull(remainingMAh: live?.remainingMAh ?? battery?.rawCurrentMAh.map(Double.init),
                                 fullMAh: battery?.fullChargeMAh.map(Double.init),
                                 voltageV: live?.batteryV ?? battery?.voltageMV.map { Double($0) / 1000 },
                                 chargeW: avg)
        }
        return nil
    }
}
