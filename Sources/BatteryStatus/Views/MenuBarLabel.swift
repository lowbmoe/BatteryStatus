import BatteryCore
import SwiftUI

struct MenuBarLabel: View {
    let monitor: PowerMonitor
    @AppStorage(SettingsKey.menuBarMode) private var mode: MenuBarMode = .auto
    @AppStorage(SettingsKey.showMenuBarIcon) private var showIcon = true
    @AppStorage(SettingsKey.showMenuBarPercent) private var showPercent = false

    var body: some View {
        let content = Self.content(monitor.display, mode: mode, showPercent: showPercent)
        if showIcon {
            Label {
                Text(content.text).monospacedDigit()
            } icon: {
                Image(systemName: content.symbol)
            }
            .labelStyle(.titleAndIcon)
        } else {
            Text(content.text).monospacedDigit()
        }
    }

    static func content(_ s: Snapshot, mode: MenuBarMode, showPercent: Bool = false) -> (symbol: String, text: String) {
        let flow = s.flow
        let pluggedIn = [.charging, .acIdle, .batteryAssist].contains(flow.state)
        let stateSymbol = UIFormat.stateSymbol(flow.state, percent: s.displayPercent)

        let symbol: String
        let powerText: String
        switch mode {
        case .auto:
            if pluggedIn {
                symbol = flow.state == .batteryAssist ? stateSymbol : "bolt.fill"
                powerText = UIFormat.compactWatts(flow.adapterW ?? flow.systemW)
            } else {
                symbol = stateSymbol
                powerText = UIFormat.compactWatts(flow.systemW)
            }
        case .system:
            symbol = stateSymbol
            powerText = UIFormat.compactWatts(flow.systemW)
        case .charger:
            symbol = "bolt.fill"
            powerText = pluggedIn ? UIFormat.compactWatts(flow.adapterW) : "Unplugged"
        case .battery:
            symbol = stateSymbol
            powerText = UIFormat.compactWatts(flow.batteryW, signed: true)
        }

        let text = showPercent ? "\(Format.percent(s.displayPercent)) \(powerText)" : powerText
        return (symbol, text)
    }
}
