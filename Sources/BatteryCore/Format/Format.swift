import Foundation

/// Display formatting shared by the app and the CLI. Missing values render as "—".
public enum Format {
    public static let dash = "—"
    /// Typographic minus used for negative values.
    public static let minus = "\u{2212}"

    private static func number(_ value: Double, decimals: Int) -> String {
        String(format: "%.\(decimals)f", value)
    }

    /// "18.4 W"; with `signed`, "+41.2 W" / "−15.6 W". Values that round to zero never get a sign.
    public static func watts(_ w: Double?, signed: Bool = false, decimals: Int = 1, unit: Bool = true) -> String {
        guard let w, w.isFinite else { return dash }
        let suffix = unit ? " W" : ""
        let threshold = 0.5 * pow(10, Double(-decimals))
        if abs(w) < threshold { return number(0, decimals: decimals) + suffix }
        let body = number(abs(w), decimals: decimals)
        if w < 0 { return minus + body + suffix }
        return (signed ? "+" : "") + body + suffix
    }

    public static func volts(_ v: Double?, decimals: Int = 2, signed: Bool = false) -> String {
        guard let v, v.isFinite else { return dash }
        let threshold = 0.5 * pow(10, Double(-decimals))
        if abs(v) < threshold { return number(0, decimals: decimals) + " V" }
        if v < 0 { return minus + number(-v, decimals: decimals) + " V" }
        return (signed ? "+" : "") + number(v, decimals: decimals) + " V"
    }

    public static func amps(_ a: Double?, decimals: Int = 2, signed: Bool = false) -> String {
        guard let a, a.isFinite else { return dash }
        if signed, a < 0 { return minus + number(-a, decimals: decimals) + " A" }
        return (signed && a > 0 ? "+" : "") + number(a, decimals: decimals) + " A"
    }

    public static func mAh(_ v: Int?) -> String {
        guard let v else { return dash }
        return "\(v) mAh"
    }

    public static func wattHours(_ wh: Double?) -> String {
        guard let wh, wh.isFinite else { return dash }
        return number(wh, decimals: 1) + " Wh"
    }

    public static func celsius(_ c: Double?) -> String {
        guard let c, c.isFinite else { return dash }
        return number(c, decimals: 1) + "°C"
    }

    public static func percent(_ p: Double?, decimals: Int = 0) -> String {
        guard let p, p.isFinite else { return dash }
        return number(p, decimals: decimals) + "%"
    }

    public static func percent(_ p: Int?) -> String {
        guard let p else { return dash }
        return "\(p)%"
    }

    /// 24-hour wall-clock time in the current time zone, "18:05:09" or "18:05",
    /// independent of the user's locale and 12/24-hour setting.
    public static func clock(_ date: Date?, seconds: Bool = true, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        guard let date else { return dash }
        let c = calendar.dateComponents([.hour, .minute, .second], from: date)
        let (h, m, sec) = (c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
        return seconds ? String(format: "%02d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", h, m)
    }

    /// "38 min", "2 hr", "3 hr 41 min".
    public static func duration(minutes: Int?) -> String {
        guard let minutes, minutes >= 0 else { return dash }
        if minutes < 60 { return "\(minutes) min" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h) hr" : "\(h) hr \(m) min"
    }

    public static func duration(seconds: TimeInterval) -> String {
        duration(minutes: Int((max(seconds, 0) / 60).rounded()))
    }

    public static func hex(_ value: Int?, digits: Int = 8) -> String {
        guard let value else { return dash }
        return String(format: "0x%0\(digits)X", UInt32(truncatingIfNeeded: value))
    }

    public static func hex16(_ value: Int?) -> String {
        guard let value else { return dash }
        return String(format: "0x%04X", UInt16(truncatingIfNeeded: value))
    }

    /// 5000 → "5V", 4500 → "4.5V", 20020 → "20.02V".
    public static func compactVolts(_ mv: Int) -> String {
        trimmed(Double(mv) / 1000) + "V"
    }

    /// (4500, 21000) → "4.5–21V".
    public static func compactVoltRange(_ loMV: Int, _ hiMV: Int) -> String {
        trimmed(Double(loMV) / 1000) + "–" + compactVolts(hiMV)
    }

    /// 3000 → "3A", 4700 → "4.7A", 1250 → "1.25A".
    public static func compactAmps(_ ma: Int) -> String {
        trimmed(Double(ma) / 1000) + "A"
    }

    private static func trimmed(_ value: Double) -> String {
        var s = String(format: "%.2f", value)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    public static func stateText(_ state: PowerState) -> String {
        switch state {
        case .charging: return "Charging"
        case .acIdle: return "Plugged In · Not Charging"
        case .batteryAssist: return "Weak Charger · Battery Assist"
        case .onBattery: return "On Battery"
        case .unknown: return "Unknown"
        }
    }

    /// Normalizes the battery condition reported by system_profiler.
    public static func conditionText(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return dash }
        switch raw.lowercased() {
        case "good", "normal": return "Normal"
        case "fair": return "Fair"
        case "poor": return "Poor"
        case "service recommended", "service battery", "check battery": return "Service Recommended"
        case "replace soon": return "Replace Soon"
        case "replace now": return "Replace Now"
        default: return raw
        }
    }

    public static func bool(_ value: Bool?) -> String {
        guard let value else { return dash }
        return value ? "Yes" : "No"
    }

    public static func familyCode(_ value: Int?) -> String {
        guard let value else { return dash }
        return AdapterFamilyCode.name(value) ?? hex(value)
    }

    public static func notChargingReason(_ value: Int?) -> String {
        guard let value else { return dash }
        return NotChargingReasons(value).summary
    }

    public static func slowChargingReason(_ value: Int?) -> String {
        guard let value else { return dash }
        return value == 0 ? "None" : "Slow Charger"
    }

    /// "0 s", "45 s", "3 min 12 s", "1 hr 15 min".
    public static func seconds(_ totalSeconds: Int?) -> String {
        guard let totalSeconds, totalSeconds >= 0 else { return dash }
        if totalSeconds < 60 { return "\(totalSeconds) s" }
        let mins = totalSeconds / 60
        let secs = totalSeconds % 60
        if mins < 60 { return secs == 0 ? "\(mins) min" : "\(mins) min \(secs) s" }
        return duration(minutes: mins)
    }

    /// Formats `FedPdSpecRevision` (USB-PD wire Spec Revision field: 0 = 1.0, 1 = 2.0, 2 = 3.0).
    public static func pdRevision(_ raw: Int?) -> String? {
        guard let raw else { return nil }
        switch raw {
        case 0: return "1.0"
        case 1: return "2.0"
        case 2: return "3.0"
        case 3: return "3.1"
        default: return "\(raw).0"
        }
    }

    /// Formats `FedPortPowerRole` (0 = Sink, 1 = Source).
    public static func powerRole(_ raw: Int?) -> String? {
        guard let raw else { return nil }
        switch raw {
        case 0: return "Sink"
        case 1: return "Source"
        default: return "\(raw)"
        }
    }
}
