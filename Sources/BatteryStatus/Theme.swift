import AppKit
import BatteryCore
import SwiftUI

/// The three power series. Colors follow the entity everywhere (panel, charts, details).
enum Series: String, CaseIterable, Identifiable {
    case system, charger, battery

    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: return "System"
        case .charger: return "Charger"
        case .battery: return "Battery"
        }
    }

    var color: Color {
        switch self {
        case .system: return Palette.system
        case .charger: return Palette.charger
        case .battery: return Palette.battery
        }
    }

    var keyPath: KeyPath<HistoryPoint, Double?> {
        switch self {
        case .system: return \.systemW
        case .charger: return \.adapterW
        case .battery: return \.batteryW
        }
    }

    /// Battery power is signed; the others are magnitudes.
    var isSigned: Bool { self == .battery }

    func value(in flow: PowerFlow) -> Double? {
        switch self {
        case .system: return flow.systemW
        case .charger: return flow.adapterW
        case .battery: return flow.batteryW
        }
    }
}

/// Colors from the dataviz reference palette (categorical slots 1–3), validated with
/// validate_palette.js against light (#ececec, #ffffff) and dark (#262626, #191919)
/// surfaces: all-pairs CVD ΔE ≥ 12.6, normal-vision ΔE ≥ 19.4. In light mode orange
/// and aqua sit below 3:1 contrast, so every series always shows its value as text.
enum Palette {
    static let system = dynamic(light: 0x257DE0, dark: 0x338CED)
    static let charger = dynamic(light: 0xF47230, dark: 0xE76624)
    static let battery = dynamic(light: 0x00B894, dark: 0x00A888)
    /// Neutral for "other / loss" rows.
    static let neutral = dynamic(light: 0x9C9C9C, dark: 0x6E6E6E)
    static let grid = dynamic(light: 0xE7E7E7, dark: 0x303030)
    static let baseline = dynamic(light: 0xC2C2C2, dark: 0x474747)
    /// Status colour: warning. Only ever paired with an icon and a text label.
    static let warning = Color(nsColor: NSColor(rgb: 0xFBB315))

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(rgb: dark) : NSColor(rgb: light)
        })
    }
}

extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
                  green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255,
                  alpha: 1)
    }
}

/// Short line key used in legends and tooltips for line series.
struct LineKey: View {
    let color: Color

    var body: some View {
        Capsule().fill(color).frame(width: 12, height: 3)
    }
}

enum UIFormat {
    /// "18.4W" for the menu bar.
    static func compactWatts(_ w: Double?, signed: Bool = false) -> String {
        guard let w else { return Format.dash }
        return Format.watts(w, signed: signed, unit: false) + "W"
    }

    static func stateSymbol(_ state: PowerState, percent: Int?) -> String {
        switch state {
        case .charging: return "battery.100percent.bolt"
        case .acIdle: return "powerplug.fill"
        case .batteryAssist: return "exclamationmark.triangle.fill"
        case .onBattery, .unknown: return batterySymbol(percent)
        }
    }

    static func batterySymbol(_ percent: Int?) -> String {
        guard let p = percent else { return "battery.50percent" }
        switch p {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}
