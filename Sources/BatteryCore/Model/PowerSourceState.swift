import Foundation

/// State reported by the public IOPS API (`IOPSCopyPowerSourcesInfo`).
public struct PowerSourceState: Sendable, Codable, Equatable {
    /// "AC Power", "Battery Power" or "UPS Power".
    public var providingSource: String?
    public var hasBattery: Bool
    public var isCharging: Bool?
    public var currentCapacity: Int?
    public var maxCapacity: Int?
    /// nil while macOS is still calculating.
    public var timeToEmptyMin: Int?
    public var timeToFullMin: Int?
    public var lowPowerMode: Bool?
    public var optimizedChargingEngaged: Bool?

    public init(providingSource: String?, hasBattery: Bool) {
        self.providingSource = providingSource
        self.hasBattery = hasBattery
    }

    public var isAC: Bool { providingSource == "AC Power" }

    /// Parses an internal-battery description dictionary from `IOPSGetPowerSourceDescription`.
    public static func parse(providingSource: String?, battery: [String: Any]?) -> PowerSourceState {
        var s = PowerSourceState(providingSource: providingSource, hasBattery: battery != nil)
        guard let d = battery else { return s }
        s.isCharging = PV.bool(d["Is Charging"])
        s.currentCapacity = PV.int(d["Current Capacity"])
        s.maxCapacity = PV.int(d["Max Capacity"])
        s.timeToEmptyMin = PV.int(d["Time to Empty"]).flatMap { $0 > 0 ? $0 : nil }
        s.timeToFullMin = PV.int(d["Time to Full Charge"]).flatMap { $0 > 0 ? $0 : nil }
        s.lowPowerMode = PV.bool(d["LPM Active"])
        s.optimizedChargingEngaged = PV.bool(d["Optimized Battery Charging Engaged"])
        if s.providingSource == nil { s.providingSource = PV.string(d["Power Source State"]) }
        return s
    }
}
