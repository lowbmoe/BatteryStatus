import Foundation

/// Charger section of `system_profiler SPPowerDataType`.
public struct SPCharger: Sendable, Codable, Equatable {
    public var connected: Bool?
    public var charging: Bool?
    public var watts: Int?
    public var name: String?
    public var manufacturer: String?
    public var serial: String?
    public var adapterID: String?
    public var family: String?
    public var firmwareVersion: String?
    public var hardwareVersion: String?
    /// Every field of the section, verbatim.
    public var fields: [RawEntry] = []
}

/// What macOS itself reports about the battery (`system_profiler SPPowerDataType -json`).
/// The "Maximum Capacity" percentage shown in System Settings only exists here.
public struct AppleReport: Sendable, Codable, Equatable {
    public var maxCapacityPercent: Int?
    public var condition: String?
    public var cycleCount: Int?
    public var stateOfCharge: Int?
    public var deviceName: String?
    public var firmwareVersion: String?
    public var hardwareRevision: String?
    public var cellRevision: String?
    public var serial: String?
    public var charger: SPCharger?

    public init() {}

    public static func parse(_ data: Data) -> AppleReport? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["SPPowerDataType"] as? [[String: Any]] else { return nil }
        var r = AppleReport()
        for item in items {
            switch item["_name"] as? String {
            case "spbattery_information":
                let health = PV.dict(item["sppower_battery_health_info"]) ?? [:]
                let model = PV.dict(item["sppower_battery_model_info"]) ?? [:]
                let charge = PV.dict(item["sppower_battery_charge_info"]) ?? [:]
                if let s = PV.string(health["sppower_battery_health_maximum_capacity"]) {
                    r.maxCapacityPercent = Int(s.replacingOccurrences(of: "%", with: ""))
                }
                r.condition = PV.string(health["sppower_battery_health"])
                r.cycleCount = PV.int(health["sppower_battery_cycle_count"])
                r.stateOfCharge = PV.int(charge["sppower_battery_state_of_charge"])
                r.deviceName = PV.string(model["sppower_battery_device_name"])
                r.firmwareVersion = PV.string(model["sppower_battery_firmware_version"])
                r.hardwareRevision = PV.string(model["sppower_battery_hardware_revision"])
                r.cellRevision = PV.string(model["sppower_battery_cell_revision"])
                r.serial = PV.string(model["sppower_battery_serial_number"])
            case "sppower_ac_charger_information":
                var c = SPCharger()
                c.connected = PV.bool(item["sppower_battery_charger_connected"])
                c.charging = PV.bool(item["sppower_battery_is_charging"])
                c.watts = PV.int(item["sppower_ac_charger_watts"])
                c.name = PV.string(item["sppower_ac_charger_name"])
                c.manufacturer = PV.string(item["sppower_ac_charger_manufacturer"])
                c.serial = PV.string(item["sppower_ac_charger_serial_number"])
                c.adapterID = PV.string(item["sppower_ac_charger_ID"]) ?? PV.int(item["sppower_ac_charger_ID"]).map(String.init)
                c.family = PV.string(item["sppower_ac_charger_family"])
                c.firmwareVersion = PV.string(item["sppower_ac_charger_firmware_version"])
                c.hardwareVersion = PV.string(item["sppower_ac_charger_hardware_version"])
                var copy = item
                copy.removeValue(forKey: "_name")
                c.fields = PV.flatten(copy)
                r.charger = c
            default:
                continue
            }
        }
        return r
    }
}
