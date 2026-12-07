import Foundation
import ServiceManagement

enum SettingsKey {
    static let menuBarMode = "menuBarMode"
    static let showMenuBarIcon = "showMenuBarIcon"
    static let showMenuBarPercent = "showMenuBarPercent"
    static let chartStyle = "powerChartStyle"
    static let panelHistoryMode = "panelHistoryMode"
    static let sampleInterval = "sampleInterval"
}

/// Mini-chart mode in the menu bar popover.
enum PanelHistoryMode: String, CaseIterable, Identifiable {
    case power, level

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .power: return "Power"
        case .level: return "Battery"
        }
    }
}

/// Power readout shown in the menu bar (combinable with icon and percentage toggles).
enum MenuBarMode: String, CaseIterable, Identifiable {
    case auto, system, charger, battery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "Auto (charger on AC, system on battery)"
        case .system: return "System Power"
        case .charger: return "Charger Input Power"
        case .battery: return "Battery Power (+ charging, − discharging)"
        }
    }
}

/// Visualization style for power history charts.
enum PowerChartStyle: String, CaseIterable, Identifiable {
    case flow, split

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flow: return "Power Flow (stacked, ≥ 0 W)"
        case .split: return "Split Tracks (System/Charger + ±Battery)"
        }
    }
}

/// Launch-at-login through SMAppService.
enum LoginItem {
    static var status: SMAppService.Status { SMAppService.mainApp.status }

    static var statusText: String {
        switch status {
        case .enabled: return "Enabled"
        case .notRegistered: return "Disabled"
        case .requiresApproval: return "Needs approval in System Settings › General › Login Items"
        case .notFound: return "Move the app to Applications to enable"
        @unknown default: return "Unknown"
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
            if status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
