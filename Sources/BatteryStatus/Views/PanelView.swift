import AppKit
import BatteryCore
import SwiftUI

/// The window that drops down from the menu bar item.
struct PanelView: View {
    let monitor: PowerMonitor

    var body: some View {
        PanelContent(snapshot: monitor.display, history: monitor.history.recent(seconds: 600))
    }
}

/// Panel layout for one snapshot and the last 10 minutes of history.
struct PanelContent: View {
    let snapshot: Snapshot
    let history: [HistoryPoint]
    var chartStyleOverride: PowerChartStyle?
    @AppStorage(SettingsKey.chartStyle) private var storedChartStyle: PowerChartStyle = .flow
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let s = snapshot
        let style = chartStyleOverride ?? storedChartStyle
        VStack(alignment: .leading, spacing: 12) {
            StatusHeader(snapshot: s)
            HeroPower(snapshot: s)
            FlowBreakdown(snapshot: s)
            MiniHistory(history: history, flow: s.flow, now: s.time, style: style)
            Divider()
            ChargerSummary(snapshot: s)
            Divider()
            BatterySummary(snapshot: s)
            Divider()
            HStack {
                Button("Details…") {
                    NSApp.activate()
                    openWindow(id: WindowID.details)
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 360)
    }
}

private struct StatusHeader: View {
    let snapshot: Snapshot

    var body: some View {
        let state = snapshot.flow.state
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: UIFormat.stateSymbol(state, percent: snapshot.displayPercent))
                    .foregroundStyle(state == .batteryAssist ? Palette.warning : Color.secondary)
                Text(Format.stateText(state)).font(.headline)
                Spacer()
                Text(Format.percent(snapshot.displayPercent)).font(.headline).monospacedDigit()
            }
            HStack {
                Text(snapshot.timeEstimateText ?? " ")
                Spacer()
                if let t = snapshot.live?.maxTempC { Text("Battery \(Format.celsius(t))").monospacedDigit() }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            if snapshot.live?.isLive == false {
                Text("Using slow telemetry (~1 min updates)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// The one big number: charger input while plugged in, system power on battery
/// (the same figure as the menu bar in "auto" mode).
private struct HeroPower: View {
    let snapshot: Snapshot

    var body: some View {
        let flow = snapshot.flow
        let pluggedIn = flow.state == .charging || flow.state == .acIdle || flow.state == .batteryAssist
        let value = pluggedIn ? (flow.adapterW ?? flow.systemW) : flow.systemW
        VStack(alignment: .leading, spacing: 0) {
            Text(pluggedIn ? "Charger Input" : "System Power")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value.map { Format.watts($0, unit: false) } ?? Format.dash)
                    .font(.system(size: 44, weight: .semibold))
                Text("W").font(.title2).foregroundStyle(.secondary)
                Spacer()
                if pluggedIn, let cap = snapshot.charger.capabilityW, let v = value, cap > 0 {
                    Text("\(Int((v / Double(cap) * 100).rounded()))% of \(cap) W")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Where the watts go, as a meter list: each row is a share of the whole.
private struct FlowBreakdown: View {
    let snapshot: Snapshot

    var body: some View {
        let f = snapshot.flow
        VStack(alignment: .leading, spacing: 6) {
            switch f.state {
            case .charging, .acIdle:
                let whole = max(f.adapterW ?? 0, (f.systemW ?? 0) + f.chargeW, 0.1)
                MeterRow(name: "System", color: Palette.system, valueText: Format.watts(f.systemW),
                         fraction: (f.systemW ?? 0) / whole)
                if f.state == .charging {
                    MeterRow(name: "Battery", color: Palette.battery, valueText: Format.watts(f.batteryW, signed: true),
                             fraction: f.chargeW / whole)
                } else {
                    MeterRow(name: "Battery", color: Palette.battery,
                             valueText: snapshot.battery?.fullyCharged == true ? "Full" : "Idle", fraction: 0)
                }
                let loss = f.lossW
                MeterRow(name: "Other Loss", color: Palette.neutral, valueText: Format.watts(loss),
                         fraction: (loss ?? 0) / whole)
            case .batteryAssist:
                let whole = max(f.systemW ?? 0, 0.1)
                MeterRow(name: "Charger", color: Palette.charger, valueText: Format.watts(f.adapterW),
                         fraction: (f.adapterW ?? 0) / whole)
                MeterRow(name: "Battery Assist", color: Palette.battery, valueText: Format.watts(f.batteryW, signed: true),
                         fraction: f.dischargeW / whole)
                Label("Charger can't keep up with load; battery is assisting", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .labelStyle(WarningLabelStyle())
            case .onBattery:
                HStack(spacing: 6) {
                    Circle().fill(Palette.battery).frame(width: 8, height: 8)
                    Text("From battery · \(Format.watts(f.batteryW, signed: true))")
                    if let v = snapshot.live?.batteryV, let a = snapshot.live?.batteryA {
                        Text("(\(Format.volts(v)) × \(Format.amps(abs(a))))").foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
            case .unknown:
                EmptyView()
            }
        }
    }
}

struct WarningLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.foregroundStyle(Palette.warning)
            configuration.title
        }
    }
}

/// One meter-list row: swatch, name, track with fill, value as text.
struct MeterRow: View {
    let name: String
    let color: Color
    let valueText: String
    let fraction: Double

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(name).frame(width: 82, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.18))
                    Capsule().fill(color).frame(width: geo.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 6)
            Text(valueText)
                .monospacedDigit()
                .frame(width: 70, alignment: .trailing)
        }
        .font(.subheadline)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(valueText)")
    }
}

private struct MiniHistory: View {
    let history: [HistoryPoint]
    let flow: PowerFlow
    let now: Date
    let style: PowerChartStyle

    var body: some View {
        let points = HistoryMath.downsample(history, maxPoints: 300)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Last 10 Minutes (W)").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            if points.count >= 2 {
                if style == .flow {
                    PowerChart(points: points, window: now.addingTimeInterval(-600)...now, compact: true, style: style)
                        .frame(height: 90)
                } else {
                    PowerChart(points: points, window: now.addingTimeInterval(-600)...now, compact: true, style: style)
                }
            } else {
                Text("Collecting data…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 90)
            }
            PowerLegend(flow: flow, visible: points.presentSeries.isEmpty ? [.system, .battery] : points.presentSeries, style: style)
        }
    }
}

private struct ChargerSummary: View {
    let snapshot: Snapshot

    var body: some View {
        let c = snapshot.charger
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Charger").foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
            if c.connected {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(c.titleText).lineLimit(1)
                        Spacer()
                        if let w = c.ratedW {
                            Text("\(w) W rated").foregroundStyle(.secondary)
                        } else if let cap = c.capabilityW {
                            Text("~\(cap) W max").foregroundStyle(.secondary)
                        }
                    }
                    let electrical: String? = {
                        guard let v = snapshot.live?.adapterV, let a = snapshot.live?.adapterA else { return nil }
                        return "\(Format.volts(v)) × \(Format.amps(a))"
                    }()
                    let line2 = [electrical, c.compactContractText.map { "Contract \($0)" }]
                        .compactMap { $0 }
                        .joined(separator: " · ")
                    Text(line2.isEmpty ? Format.dash : line2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    let line3Parts: [String] = [
                        c.portDisplayText,
                        c.orientationText,
                        Format.pdRevision(c.pdSpecRevision).map { "PD \($0)" },
                        c.powerDistribution?.inputPowerW.map { "PMU \(Format.watts($0, decimals: 0))" },
                    ].compactMap { $0 }
                    Text(line3Parts.isEmpty ? (c.familyName ?? Format.dash) : line3Parts.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            } else {
                Text("Not Connected")
                Spacer()
            }
        }
        .font(.subheadline)
        .monospacedDigit()
    }
}

private struct BatterySummary: View {
    let snapshot: Snapshot

    var body: some View {
        let b = snapshot.battery
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Battery").foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
            if let b {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Health \(Format.percent(snapshot.apple?.maxCapacityPercent)) Apple · \(Format.percent(b.measuredHealthPercent)) actual")
                        Spacer()
                        Text("\(b.cycleCount.map(String.init) ?? Format.dash) cycles").foregroundStyle(.secondary)
                    }
                    if let live = snapshot.live, !live.cellVoltages.isEmpty {
                        let cells = live.cellVoltages.map { String(format: "%.2f", $0) }.joined(separator: " / ")
                        Text("Cells \(cells) V · Δ \(live.cellImbalanceMV.map { "\(Int($0.rounded())) mV" } ?? Format.dash)")
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("No battery detected")
                Spacer()
            }
        }
        .font(.subheadline)
        .monospacedDigit()
    }
}
