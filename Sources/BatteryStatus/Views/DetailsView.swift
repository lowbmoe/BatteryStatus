import AppKit
import BatteryCore
import Charts
import SwiftUI

enum DetailSection: String, CaseIterable, Identifiable {
    case live, level, charger, battery, health, raw, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .live: return "Live Power"
        case .level: return "Battery Level"
        case .charger: return "Charger"
        case .battery: return "Battery"
        case .health: return "Health Trend"
        case .raw: return "Raw Data"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .live: return "bolt.horizontal"
        case .level: return "chart.xyaxis.line"
        case .charger: return "powerplug"
        case .battery: return "battery.75percent"
        case .health: return "chart.line.downtrend.xyaxis"
        case .raw: return "list.bullet.rectangle"
        case .settings: return "gearshape"
        }
    }
}

struct DetailsView: View {
    let monitor: PowerMonitor
    @Bindable var router: AppRouter
    var chartStyleOverride: PowerChartStyle?

    init(monitor: PowerMonitor, router: AppRouter, chartStyleOverride: PowerChartStyle? = nil) {
        self.monitor = monitor
        self.router = router
        self.chartStyleOverride = chartStyleOverride
    }

    init(monitor: PowerMonitor, initialSection: DetailSection = .live, chartStyleOverride: PowerChartStyle? = nil) {
        self.monitor = monitor
        self.router = AppRouter(detailSection: initialSection)
        self.chartStyleOverride = chartStyleOverride
    }

    var body: some View {
        NavigationSplitView {
            List(DetailSection.allCases, selection: Binding<DetailSection?>(
                get: { router.detailSection },
                set: { if let next = $0 { router.detailSection = next } }
            )) { s in
                Label(s.title, systemImage: s.symbol).tag(s)
            }
            .navigationSplitViewColumnWidth(min: 150, ideal: 170)
        } detail: {
            switch router.detailSection {
            case .live: LiveSection(monitor: monitor, chartStyleOverride: chartStyleOverride)
            case .level: BatteryLevelSection(monitor: monitor)
            case .charger: ChargerSection(snapshot: monitor.display, session: monitor.session,
                                          onRefresh: { monitor.refreshPortsNow() })
            case .battery: BatterySection(snapshot: monitor.display, appleReportTime: monitor.appleReportTime)
            case .health: HealthSection(records: monitor.healthRecords, logError: monitor.healthLogError)
            case .raw: RawDataSection(monitor: monitor)
            case .settings: SettingsView(monitor: monitor, embedded: true)
            }
        }
    }
}

// MARK: - Shared row helpers

private struct Row: View {
    let label: String
    let value: String
    var note: String?

    init(_ label: String, _ value: String, note: String? = nil) {
        self.label = label
        self.value = value
        self.note = note
    }

    var body: some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 1) {
                Text(value).monospacedDigit().textSelection(.enabled)
                if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
        } label: {
            Text(label)
        }
    }
}

/// KPI tile: label, value, line key carrying the series identity.
private struct StatTile: View {
    let series: Series
    let value: Double?
    /// Shown instead of "—" when there is no value for a known reason.
    var placeholder: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                LineKey(color: series.color)
                Text(series == .battery ? "Battery (+ charge, − drain)" : series.name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if value == nil, let placeholder {
                Text(placeholder)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.secondary)
            } else {
                Text(Format.watts(value, signed: series.isSigned))
                    .font(.system(size: 26, weight: .semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Live

private struct LiveSection: View {
    let monitor: PowerMonitor
    var chartStyleOverride: PowerChartStyle?
    @AppStorage(SettingsKey.chartStyle) private var storedChartStyle: PowerChartStyle = .flow
    @State private var minutes = 10
    @State private var showTable = false

    var body: some View {
        let s = monitor.display
        let live = s.live
        let style = chartStyleOverride ?? storedChartStyle
        Form {
            Section {
                HStack(spacing: 16) {
                    StatTile(series: .system, value: s.flow.systemW)
                    StatTile(series: .charger, value: s.flow.adapterW, placeholder: s.charger.connected ? nil : "Unplugged")
                    StatTile(series: .battery, value: s.flow.batteryW)
                }
                .padding(.vertical, 4)
                Row("Status", Format.stateText(s.flow.state), note: live?.isLive == false ? "Slow telemetry (~1 min)" : nil)
                if s.flow.state == .charging || s.flow.state == .acIdle {
                    Row("Other Loss", Format.watts(s.flow.lossW), note: "Charger input − system − battery")
                }
            }

            Section {
                HStack {
                    Picker("Time Range", selection: $minutes) {
                        Text("5 min").tag(5)
                        Text("10 min").tag(10)
                        Text("30 min").tag(30)
                        Text("1 hr").tag(60)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Spacer()
                    HStack(spacing: 6) {
                        Text("Table")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Toggle("Table", isOn: $showTable)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.small)
                    }
                }
                let span = Double(minutes) * 60
                let recent = monitor.history.recent(seconds: span, now: s.time)
                if showTable {
                    MinuteTable(rows: HistoryMath.perMinute(recent).reversed())
                } else if recent.count >= 2 {
                    if style == .flow {
                        PowerChart(points: HistoryMath.downsample(recent, maxPoints: 600, windowSpan: span),
                                   window: s.time.addingTimeInterval(-span)...s.time,
                                   style: style)
                            .frame(height: 230)
                    } else {
                        PowerChart(points: HistoryMath.downsample(recent, maxPoints: 600, windowSpan: span),
                                   window: s.time.addingTimeInterval(-span)...s.time,
                                   style: style)
                    }
                    PowerLegend(flow: s.flow, visible: recent.presentSeries, style: style)
                } else {
                    Text("Collecting data…").foregroundStyle(.secondary)
                }
            } header: {
                Text("Power History (W)")
            }

            Section("Voltage & Current") {
                // Unplugged, the input sensors read noise (≈0.04 V), so do not show them.
                Row("Charger Input", s.charger.connected ? "\(Format.volts(live?.adapterV)) × \(Format.amps(live?.adapterA))" : "Not Connected")
                Row("Battery", "\(Format.volts(live?.batteryV)) × \(Format.amps(live?.batteryA, signed: true))")
            }

            Section("Time Remaining") {
                Row("System Estimate", s.timeEstimateText ?? Format.dash)
                Row("60-Second Average", Format.duration(minutes: monitor.averagedEstimateMin),
                    note: s.flow.state == .charging ? "To full" : "To empty")
                Row("Remaining Energy", Format.wattHours(live?.remainingWh), note: "Remaining capacity × current voltage")
            }

            if let session = monitor.session {
                Section("Current Session") {
                    Row("Connected At", Format.clock(session.start, seconds: false))
                    Row("Peak Input", Format.watts(session.peakInputW))
                    Row("Average Input", Format.watts(session.averageInputW))
                    Row("Energy Into Battery", Format.wattHours(session.energyIntoBatteryWh))
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Live Power")
    }
}

// MARK: - 24h Battery Level

struct BatteryLevelSection: View {
    let monitor: PowerMonitor
    var entriesOverride: [ChargeEntry]?
    var snapshotOverride: Snapshot?
    @State private var hours = 24

    var body: some View {
        let s = snapshotOverride ?? monitor.display
        let entries = entriesOverride ?? monitor.chargeEntries
        let span = Double(hours) * 3600
        let window = s.time.addingTimeInterval(-span)...s.time
        let timeline = ChargeHistoryMath.buildTimeline(entries: entries, window: window, liveSnapshot: s)
        let summary = timeline.summary
        let hasEstimated = timeline.points.contains(where: { $0.isEstimated && $0.regime.isCharging })

        Form {
            Section {
                HStack(spacing: 16) {
                    LevelMetricTile(
                        title: "Current Level",
                        color: s.flow.state == .charging ? Palette.battery : Palette.system,
                        dashed: false,
                        value: Format.percent(s.displayPercent),
                        note: s.live?.stateOfChargePercent.map { "True SoC \(Format.percent($0, decimals: 1))" }
                    )
                    LevelMetricTile(
                        title: "\(hours)h Range",
                        color: Palette.charger,
                        dashed: false,
                        value: rangeText(summary),
                        note: deltaText(summary.netDeltaPercent)
                    )
                    LevelMetricTile(
                        title: "Active Drain",
                        color: Palette.system,
                        dashed: false,
                        value: summary.activeDrainPerHour.map(BatteryLevelTooltip.rateText) ?? Format.dash,
                        note: summary.activeBatteryDuration >= 60 ? "\(Format.duration(seconds: summary.activeBatteryDuration)) active" : "No active drain"
                    )
                    LevelMetricTile(
                        title: "Sleep Standby",
                        color: Palette.neutral,
                        dashed: true,
                        value: summary.standbyDrainPerHour.map(BatteryLevelTooltip.rateText) ?? Format.dash,
                        note: summary.inactiveBatteryDuration >= 60 ? "\(Format.duration(seconds: summary.inactiveBatteryDuration)) asleep" : "No sleep on battery"
                    )
                }
                .padding(.vertical, 4)
            }

            Section {
                HStack {
                    Picker("Window", selection: $hours) {
                        Text("1 hr").tag(1)
                        Text("6 hr").tag(6)
                        Text("12 hr").tag(12)
                        Text("24 hr").tag(24)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Spacer()
                }
                if timeline.points.count >= 2 {
                    BatteryLevelChart(timeline: timeline, window: window, compact: false)
                        .frame(height: 230)
                    BatteryLevelLegend(timeline: timeline, compact: false)
                    Text(hasEstimated
                         ? "Solid lines show active usage and live charging; dashed lines indicate sleep or unmonitored spans (unobserved sleep charging follows a Li-ion CC/CV taper + hold model)."
                         : "Solid lines show active usage and live charging; dashed lines over shaded spans indicate Mac sleep or unmonitored periods.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Collecting battery percentage history…")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Battery Percentage (0–100%)")
            }

            Section("Activity & Charging Segments") {
                if timeline.segments.isEmpty {
                    Text("No segments recorded in this window yet").foregroundStyle(.secondary)
                } else {
                    Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 5) {
                        GridRow {
                            Text("Period").gridColumnAlignment(.leading)
                            Text("State").gridColumnAlignment(.leading)
                            Text("Duration")
                            Text("Level")
                            Text("Rate")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        Divider()
                        ForEach(timeline.segments.reversed()) { seg in
                            let lowBat = seg.regime == .activeBattery && min(seg.startPercent, seg.endPercent) <= 20
                            let style = BatteryLevelChart.visualStyle(for: seg.regime, lowBattery: lowBat)
                            GridRow {
                                Text("\(Format.clock(seg.start, seconds: false)) – \(Format.clock(seg.end, seconds: false))")
                                    .gridColumnAlignment(.leading)
                                HStack(spacing: 5) {
                                    if style.dashed {
                                        DashedLineKey(color: style.color)
                                    } else {
                                        LineKey(color: style.color)
                                    }
                                    Text(seg.regime.title + (seg.containsEstimatedCurve && seg.regime.isCharging ? " (CC/CV)" : ""))
                                }
                                .gridColumnAlignment(.leading)
                                Text(Format.duration(seconds: seg.duration))
                                Text("\(Int(seg.startPercent.rounded()))% → \(Int(seg.endPercent.rounded()))%")
                                Text(seg.ratePerHour.map(BatteryLevelTooltip.rateText) ?? Format.dash)
                            }
                            .monospacedDigit()
                        }
                    }
                    .textSelection(.enabled)
                }
                if let error = monitor.chargeLogError {
                    Label("Failed to write charge log: \(error)", systemImage: "exclamationmark.triangle.fill")
                        .labelStyle(WarningLabelStyle())
                        .font(.caption)
                }
                Text(ChargeLog.defaultURL.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Battery Level")
    }

    private func rangeText(_ summary: ChargeWindowSummary) -> String {
        guard let lo = summary.minPercent, let hi = summary.maxPercent else { return Format.dash }
        return lo == hi ? "\(lo)%" : "\(lo)%–\(hi)%"
    }

    private func deltaText(_ delta: Int?) -> String? {
        guard let delta else { return nil }
        if delta == 0 { return "Net 0%" }
        let sign = delta > 0 ? "+" : Format.minus
        return "Net \(sign)\(abs(delta))%"
    }
}

private struct LevelMetricTile: View {
    let title: String
    let color: Color
    let dashed: Bool
    let value: String
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if dashed {
                    DashedLineKey(color: color)
                } else {
                    LineKey(color: color)
                }
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 22, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Table view of the chart: one averaged row per minute, newest first.
private struct MinuteTable: View {
    let rows: [HistoryPoint]

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 4) {
            GridRow {
                Text("Time").gridColumnAlignment(.leading)
                ForEach(Series.allCases) { Text($0.name) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Divider()
            ForEach(rows) { row in
                GridRow {
                    Text(Format.clock(row.time, seconds: false))
                    ForEach(Series.allCases) { s in
                        Text(Format.watts(row[keyPath: s.keyPath], signed: s.isSigned))
                    }
                }
                .monospacedDigit()
            }
        }
        .textSelection(.enabled)
    }
}

// MARK: - Charger

struct ChargerSection: View {
    let snapshot: Snapshot
    let session: ChargeSession?
    var onRefresh: (() -> Void)?

    var body: some View {
        let s = snapshot
        let c = s.charger
        let allPorts = s.ports.isEmpty ? c.allPorts : s.ports
        let hasOutgoingOrPorts = !s.powerOut.isEmpty || !allPorts.isEmpty
        Group {
            if !c.connected && !hasOutgoingOrPorts {
                ContentUnavailableView("No Charger Connected", systemImage: "powerplug",
                                       description: Text("Connect a charger or USB-C device to see power negotiation, cable eMarker, and port telemetry."))
            } else {
                Form {
                    if c.connected {
                        liveInputSection(s: s, c: c)
                        powerLimitsSection(s: s, c: c)
                        identitySection(c: c)
                        usbPDSection(c: c)
                        controllerDiagnosticsSection(c: c)
                    } else {
                        Section("Charger Input") {
                            let statusNote: String = {
                                if s.powerOut.isEmpty {
                                    return "Connect a charger to see USB-PD input profiles and live input power"
                                }
                                if s.powerOut.count > 1, let total = s.totalPowerOutW {
                                    return "Running on battery · Supplying \(Format.watts(total)) across \(s.powerOut.count) USB-C ports"
                                }
                                return "Running on battery while supplying outgoing USB-C power"
                            }()
                            Row("Status", "Not Connected", note: statusNote)
                        }
                    }
                    powerOutSections(ports: s.powerOut)
                    allPortsSection(ports: allPorts)
                }
                .formStyle(.grouped)
            }
        }
        .navigationTitle("Charger")
        .toolbar {
            if let onRefresh {
                Button {
                    onRefresh()
                } label: {
                    Label("Refresh Ports", systemImage: "arrow.clockwise")
                }
                .help("Re-read USB-C port, outgoing power, and cable eMarker status")
            }
        }
        .onAppear {
            onRefresh?()
        }
    }

    @ViewBuilder
    private func liveInputSection(s: Snapshot, c: ChargerInfo) -> some View {
        Section("Live Input") {
            Row("Input Power", Format.watts(s.flow.adapterW))
            Row("Voltage × Current", "\(Format.volts(s.live?.adapterV)) × \(Format.amps(s.live?.adapterA))")
            if let drop = c.voltageDropV(liveV: s.live?.adapterV), let neg = c.negotiatedVoltageV {
                let pct = abs(drop) / neg * 100
                let note = drop < -0.05
                    ? "From \(Format.volts(neg)) negotiated (\(Format.percent(pct, decimals: 1)) sag)"
                    : "From \(Format.volts(neg)) negotiated"
                Row("Voltage Drop", Format.volts(drop, signed: true), note: note)
            }
            if let cap = c.capabilityW, let w = s.flow.adapterW, cap > 0 {
                Row("Load vs. Rating", Format.percent(w / Double(cap) * 100),
                    note: c.ratedW != nil ? "Rated \(cap) W" : "Max fixed profile: \(cap) W")
            }
            if let budgetW = c.powerDistribution?.inputPowerW, let w = s.flow.adapterW, budgetW > 0 {
                Row("Load vs. PMU Budget", Format.percent(w / budgetW * 100),
                    note: "Allocated \(Format.watts(budgetW))")
            }
            if let eff = s.flow.efficiencyPercent {
                let lossNotes = [
                    s.flow.lossW.map { "Live loss \(Format.watts($0))" },
                    c.telemetryEfficiencyLossW.map { "Avg loss \(Format.watts($0))" },
                ].compactMap { $0 }
                Row("Conversion Efficiency", Format.percent(eff, decimals: 1),
                    note: lossNotes.isEmpty ? nil : lossNotes.joined(separator: " · "))
            } else if let avgLoss = c.telemetryEfficiencyLossW {
                Row("Avg Conversion Loss", Format.watts(avgLoss), note: "PowerTelemetryData rolling average")
            }
            if let busV = s.live?.mainBusVoltageV {
                Row("System Main Rail (PPBUS)", Format.volts(busV), note: "DC-DC converter output (VP0R)")
            }
            if let chgTemp = s.live?.chargerTempC {
                Row("Charger IC Temp", Format.celsius(chgTemp), note: "Charger proximity sensor (TCHP)")
            }
            if let session {
                let mins = session.durationMinutes(at: s.time)
                Row("Session Started", Format.clock(session.start, seconds: false),
                    note: mins >= 1 ? "Connected \(Format.duration(minutes: mins))" : nil)
                Row("Session Peak / Average", "\(Format.watts(session.peakInputW)) / \(Format.watts(session.averageInputW))")
                if session.peakCurrentA != nil || session.minVoltageV != nil {
                    let vRange = (session.minVoltageV != nil && session.peakVoltageV != nil)
                        ? "\(Format.volts(session.minVoltageV))–\(Format.volts(session.peakVoltageV))"
                        : Format.dash
                    Row("Session Current / Voltage", "\(Format.amps(session.peakCurrentA)) peak · \(vRange)")
                }
                Row("Session Energy", "\(Format.wattHours(session.energyFromAdapterWh)) in · \(Format.wattHours(session.energyIntoBatteryWh)) to battery")
            }
        }
    }

    @ViewBuilder
    private func powerLimitsSection(s: Snapshot, c: ChargerInfo) -> some View {
        let ipd = c.powerDistribution
        let ctrl = c.chargerController
        let live = s.live
        let hasSMC = live?.chargerTargetCurrentA != nil || live?.chargerTargetCellVoltageV != nil
            || live?.chargerMaxInputCurrentA != nil || live?.gaugeRequestedCurrentA != nil
        if ipd != nil || ctrl != nil || c.adapterPowerTier != nil || hasSMC {
            Section("Power Limits & Controller") {
                if let ipd, let pW = ipd.inputPowerW {
                    let vaNote = (ipd.inputVoltageV != nil && ipd.inputCurrentA != nil)
                        ? "\(Format.volts(ipd.inputVoltageV)) × \(Format.amps(ipd.inputCurrentA)) (Input Power Distribution)"
                        : "Input Power Distribution"
                    Row("PMU Input Budget", Format.watts(pW), note: vaNote)
                }
                if let ctrl, ctrl.pmuConfigurationMA != nil || ctrl.pmuConfiguredMA != nil {
                    let configA = ctrl.pmuConfigurationMA.map { Double($0) / 1000 }
                    let activeA = ctrl.pmuConfiguredMA.map { Double($0) / 1000 }
                    Row("PMU Current Limit", Format.amps(configA ?? activeA),
                        note: activeA != nil && configA != nil ? "Active configured \(Format.amps(activeA)) (CHI1 / CHA1)" : nil)
                }
                if let maxIn = live?.chargerMaxInputCurrentA {
                    Row("Hardware Input Ceiling", Format.amps(maxIn), note: "Charger max input current (CHIM)")
                }
                if live?.chargerTargetCurrentA != nil || live?.chargerTargetCellVoltageV != nil {
                    let cellCount = max(live?.cellVoltages.count ?? 3, 1)
                    let parts = [
                        live?.chargerTargetCellVoltageV.map { "\(Format.volts($0, decimals: 3))/cell" },
                        live?.chargerTargetCurrentA.map { Format.amps($0) },
                    ].compactMap { $0 }
                    let packNote = live?.chargerTargetCellVoltageV.map {
                        "≈ \(Format.volts($0 * Double(cellCount))) pack (\(cellCount)S) · CHBV / CHBI"
                    }
                    Row("Charger Target", parts.joined(separator: " · "), note: packNote)
                }
                if live?.gaugeRequestedVoltageV != nil || live?.gaugeRequestedCurrentA != nil {
                    let parts = [
                        live?.gaugeRequestedVoltageV.map { Format.volts($0) },
                        live?.gaugeRequestedCurrentA.map { Format.amps($0) },
                    ].compactMap { $0 }
                    Row("Battery Gauge Request", parts.joined(separator: " · "), note: "SBS requested ceiling (B0RV / B0RI)")
                }
                if let ipd {
                    let ratioNote: String? = {
                        var parts: [String] = []
                        if let r = ipd.ratioPercent { parts.append("IPD ratio \(r)%") }
                        if let o = ipd.ratioOverride {
                            parts.append("override \(o)%")
                            if let w = ipd.wattageOverrideMW { parts.append("ceiling \(Format.watts(Double(w) / 1000, decimals: 0))") }
                        }
                        return parts.isEmpty ? nil : parts.joined(separator: " · ")
                    }()
                    Row("Charging Allowed", Format.bool(ipd.chargingAllowed), note: ratioNote)
                }
                if let ctrl {
                    if let cap = ctrl.externalChargeCapable {
                        Row("External Charge Capable", Format.bool(cap))
                    }
                    Row("Not Charging Reason", Format.notChargingReason(ctrl.notChargingReason),
                        note: ctrl.notChargingReason.flatMap { $0 != 0 ? Format.hex($0) : nil })
                    Row("Slow Charging", Format.slowChargingReason(ctrl.slowChargingReason),
                        note: ctrl.slowChargingReason.flatMap { $0 != 0 ? Format.hex($0) : nil })
                    if let thermal = ctrl.timeThermallyLimitedSec {
                        Row("Thermal Limit Time", Format.seconds(thermal),
                            note: thermal > 0 ? "Cumulative seconds throttled for heat" : nil)
                    }
                }
                if let tier = c.adapterPowerTier {
                    Row("Adapter Power Tier", "Tier \(tier)")
                }
                if c.connectedAdapterCount > 1 {
                    Row("Connected Sources", "\(c.connectedAdapterCount) adapters attached")
                }
            }
        }
    }

    @ViewBuilder
    private func identitySection(c: ChargerInfo) -> some View {
        Section("Adapter Identity") {
            Row("Name", c.name ?? c.titleText,
                note: c.name == nil && c.vendorName != nil ? "Inferred from USB-PD Vendor ID" : nil)
            Row("Manufacturer", c.manufacturer ?? c.vendorName ?? Format.dash)
            if let pType = c.partnerIdentity?.productTypeName {
                Row("Product Type", pType, note: c.partnerIdentity?.connectorTypeName)
            }
            if let model = c.model {
                Row("Model", model)
            }
            Row("Rated Power", c.ratedW.map { "\($0) W" } ?? Format.dash,
                note: c.compactContractText.map { "Negotiated \($0)" })
            let familyNotes = [
                c.familyName != nil ? Format.hex(c.familyCode) : nil,
                c.adapterDescription,
            ].compactMap { $0 }
            Row("Family", Format.familyCode(c.familyCode),
                note: familyNotes.isEmpty ? nil : familyNotes.joined(separator: " · "))
            let legalNote: String? = {
                guard let reg = c.vendorRegisteredName, reg != c.vendorName else { return nil }
                return reg
            }()
            let vidNotes = [
                legalNote,
                c.bcdDevice.map { "bcdDevice \(Format.hex16($0))" },
                c.certStatXID.map { "XID \(String(format: "0x%08X", $0))" },
            ].compactMap { $0 }
            Row("VID / PID", "\(Format.hex16(c.vendorID))\(c.vendorName.map { " (\($0))" } ?? "") / \(Format.hex16(c.productID))",
                note: vidNotes.isEmpty ? nil : vidNotes.joined(separator: " · "))
            if let adapterID = c.adapterID, adapterID != 0 {
                Row("Adapter ID", Format.hex16(adapterID))
            }
            Row("Serial Number", c.serial ?? Format.dash)
            Row("Firmware / Hardware", "\(c.firmwareVersion ?? Format.dash) / \(c.hardwareVersion ?? Format.dash)")
            Row("Wireless", Format.bool(c.isWireless))
            if c.cableSummary != nil || c.cableVendorID != nil {
                let cableNotes = cableDetailNotes(
                    vdo: c.cableVDO, vendorID: c.cableVendorID, productID: c.cableProductID,
                    vendorName: c.cableVendorName, registeredName: c.cableVendorRegisteredName,
                    specRev: c.cableSpecRevision, hasSOPDoublePrime: c.hasSOPDoublePrime)
                Row("Cable / eMarker", c.cableSummary ?? "Detected",
                    note: cableNotes.isEmpty ? nil : cableNotes.joined(separator: " · "))
            }
            if c.partnerBatterySoC != nil || c.partnerBatteryRemainingMAh != nil {
                let capNote = (c.partnerBatteryRemainingMAh != nil && c.partnerBatteryDesignMAh != nil)
                    ? "\(Format.mAh(c.partnerBatteryRemainingMAh)) / \(Format.mAh(c.partnerBatteryDesignMAh))"
                    : nil
                Row("Partner Battery", Format.percent(c.partnerBatterySoC), note: capNote)
            }
        }
    }

    @ViewBuilder
    private func usbPDSection(c: ChargerInfo) -> some View {
        Section("USB-PD Negotiation & Profiles") {
            let contractNote: String? = {
                if let raw = c.rawContractRDO {
                    return "RDO \(String(format: "0x%08X", raw))"
                }
                if let idx = c.activeProfileIndex {
                    return "Active profile slot #\(c.profilePosition(at: idx)) (RDO omitted by controller)"
                }
                return nil
            }()
            Row("Active Contract", c.contractText ?? Format.dash, note: contractNote)
            let portNotes = [
                c.portName != nil ? c.portIndex.map { "Controller #\($0)" } : nil,
                c.orientationText.map { "\($0) orientation" },
            ].compactMap { $0 }
            Row("Port", c.portDisplayText ?? Format.dash,
                note: portNotes.isEmpty ? nil : portNotes.joined(separator: " · "))
            Row("PD Revision", Format.pdRevision(c.pdSpecRevision).map { "PD \($0)" } ?? Format.dash)
            if let modes = c.detectedSourceModesText {
                Row("Detected Sources", modes, note: "PortControllerSrcTypes (D<p>ST / Rp / BrickID)")
            }
            let capTags = capabilityTags(for: c)
            if !capTags.isEmpty {
                Row("Capabilities", capTags.joined(separator: " · "))
            }
            let powerRole = c.statusPortRole ?? Format.powerRole(c.portPowerRole)
            if powerRole != nil || c.statusDataRole != nil {
                let roleParts = [
                    powerRole.map { "Power: \($0)" },
                    c.statusDataRole.map { "Data: \($0)" },
                ].compactMap { $0 }
                Row("Local Port Role", roleParts.joined(separator: " · "))
            }
            if let mismatch = c.capabilityMismatch {
                Row("Capability Mismatch", mismatch ? "Yes (sink demand exceeds source)" : "No")
            }
            if !c.profiles.isEmpty {
                let fixedCount = c.profiles.filter { if case .fixed = $0 { return true }; return false }.count
                let ppsCount = c.profiles.filter { if case .pps = $0 { return true }; return false }.count
                let eprCount = c.eprPDOCount ?? 0
                let countSummary = "\(fixedCount) Fixed" + (ppsCount > 0 ? " · \(ppsCount) PPS" : "") + (eprCount > 0 ? " · \(eprCount) EPR" : "")
                VStack(alignment: .leading, spacing: 6) {
                    Text("Source Profiles (\(countSummary))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ProfileTable(profiles: c.profiles, positions: c.profilePositions, active: c.activeProfileIndex)
                }
                .padding(.vertical, 2)
            }
        }
    }

    @ViewBuilder
    private func controllerDiagnosticsSection(c: ChargerInfo) -> some View {
        let hasDiag = c.controllerFWVersion != nil || c.fetStatus != nil || c.portAttachCount != nil || c.portHardResetCount != nil
        if hasDiag {
            Section("Port Controller Diagnostics") {
                if let fw = c.controllerFWVersion {
                    Row("Controller Firmware", Format.hex(fw))
                }
                if let fet = c.fetStatus {
                    Row("Input Power FET", fet == 0 ? "Open (0x00)" : "Conducting (\(Format.hex(fet, digits: 2)))")
                }
                if let maxMW = c.portMaxPowerMW {
                    Row("Port Max Budget", Format.watts(Double(maxMW) / 1000, decimals: 0))
                }
                if let pdst = c.pdState {
                    Row("PD Policy State", "\(pdst)")
                }
                if c.statusRegHex != nil || c.dataStatusRegHex != nil {
                    Row("Status / Data Status Reg", "\(c.statusRegHex ?? Format.dash) / \(c.dataStatusRegHex ?? Format.dash)")
                }
                if c.portAttachCount != nil || c.portDetachCount != nil {
                    let eventsNote = [
                        c.portConnectionCount.map { "Connections: \($0)" },
                        c.portPlugEventCount.map { "Plug events: \($0)" },
                    ].compactMap { $0 }.joined(separator: " · ")
                    Row("Attach / Detach Count",
                        "\(c.portAttachCount.map(String.init) ?? Format.dash) / \(c.portDetachCount.map(String.init) ?? Format.dash)",
                        note: eventsNote.isEmpty ? nil : eventsNote)
                }
                let faults = [
                    c.portOvercurrentCount.map { "Overcurrent: \($0)" },
                    c.portShortDetectCount.map { "Short detect: \($0)" },
                ].compactMap { $0 }.joined(separator: " · ")
                Row("Hard Resets / I2C Errors",
                    "\(c.portHardResetCount ?? 0) / \(c.portI2CErrorCount ?? 0)",
                    note: faults.isEmpty ? nil : faults)
                if c.portPowerRoleSwaps != nil || c.portDataRoleSwaps != nil {
                    Row("Role Swaps (Power / Data)", "\(c.portPowerRoleSwaps ?? 0) / \(c.portDataRoleSwaps ?? 0)")
                }
            }
        }
    }

    private enum PowerOutSectionItem: Identifiable {
        case output(PowerOutPortInfo)
        case cable(PowerOutPortInfo)

        var id: String {
            switch self {
            case let .output(p): return "out-\(p.controllerIndex)"
            case let .cable(p): return "cable-\(p.controllerIndex)"
            }
        }
    }

    @ViewBuilder
    private func powerOutSections(ports: [PowerOutPortInfo]) -> some View {
        let items: [PowerOutSectionItem] = ports.flatMap { port -> [PowerOutSectionItem] in
            var out: [PowerOutSectionItem] = [.output(port)]
            if port.cableSummary != nil || port.cableVendorID != nil || port.vconnActive == true {
                out.append(.cable(port))
            }
            return out
        }
        ForEach(items) { item in
            switch item {
            case let .output(port):
                let headerTitle: String = {
                    let cc = port.orientationText.map { " (\($0))" } ?? ""
                    return "Power Output · \(port.portName)\(cc)"
                }()
                Section(headerTitle) {
                    if port.livePowerW != nil || port.liveVoltageV != nil || port.liveCurrentA != nil {
                        let vaText: String? = {
                            guard let v = port.liveVoltageV, let a = port.liveCurrentA else { return nil }
                            return "\(Format.volts(v)) × \(Format.amps(a))"
                        }()
                        let filteredNote = port.filteredPowerW.map { "Filtered \(Format.watts($0))" }
                        let liveNotes = [vaText, filteredNote].compactMap { $0 }
                        Row("Live Output", Format.watts(port.livePowerW),
                            note: liveNotes.isEmpty ? nil : liveNotes.joined(separator: " · "))
                    }

                    if let negotiated = port.negotiatedContractText {
                        let poolNotes = [
                            port.usbWakePoolPowerMW.flatMap { $0 > 0 ? "Wake pool \(Format.watts(Double($0) / 1000))" : nil },
                            port.usbSleepPoolPowerMW.flatMap { $0 > 0 ? "Sleep pool \(Format.watts(Double($0) / 1000))" : nil },
                        ].compactMap { $0 }
                        Row("Negotiated Output", negotiated,
                            note: poolNotes.isEmpty ? "Mac outgoing VBUS contract (PowerOutDetails)" : poolNotes.joined(separator: " · "))
                    }

                    if let role = port.roleSummary {
                        let vconnNote: String? = {
                            var parts: [String] = []
                            if let ma = port.vconnCurrentMA, ma > 0 { parts.append("VCONN \(ma) mA") }
                            if let mw = port.vconnPowerMW, mw > 0 {
                                parts.append(mw < 1000 ? "\(mw) mW" : Format.watts(Double(mw) / 1000))
                            }
                            if let maxMA = port.vconnMaxCurrentMA { parts.append("VCONN limit \(maxMA) mA") }
                            return parts.isEmpty ? nil : parts.joined(separator: " · ")
                        }()
                        Row("Port Role", role, note: vconnNote)
                    }

                    let deviceNotes = [
                        port.manufacturer ?? port.vendorName,
                        port.partnerIdentity?.productTypeName,
                        Format.pdRevision(port.pdSpecRevision).map { "PD \($0)" },
                        port.dualRolePower == true ? "Dual-Role Power" : nil,
                    ].compactMap { $0 }
                    Row("Device", port.titleText,
                        note: deviceNotes.isEmpty ? nil : deviceNotes.joined(separator: " · "))

                    if let speed = port.usbSpeed {
                        Row("Device USB Link", speed)
                    }

                    if port.vendorID != nil || port.productID != nil {
                        let legalNote: String? = {
                            guard let reg = port.vendorRegisteredName, reg != port.vendorName else { return nil }
                            return reg
                        }()
                        let vidNotes = [
                            legalNote,
                            port.bcdDevice.map { "bcdDevice \(Format.hex16($0))" },
                            port.certStatXID.map { "XID \(String(format: "0x%08X", $0))" },
                        ].compactMap { $0 }
                        Row("Device VID / PID",
                            "\(Format.hex16(port.vendorID))\(port.vendorName.map { " (\($0))" } ?? "") / \(Format.hex16(port.productID))",
                            note: vidNotes.isEmpty ? nil : vidNotes.joined(separator: " · "))
                    }
                }

            case let .cable(port):
                Section("Type-C Cable (eMarker) · \(port.portName)") {
                    if let vdo = port.cableVDO {
                        let typeNotes = [
                            vdo.connectorType,
                            vdo.latencyText,
                            Format.pdRevision(port.cableSpecRevision).map { "PD \($0)" },
                            port.hasSOPDoublePrime ? "SOP'' far-end" : nil,
                        ].compactMap { $0 }
                        Row("Cable Type", vdo.isActive ? "Active Cable" : "Passive Cable",
                            note: typeNotes.isEmpty ? nil : typeNotes.joined(separator: " · "))

                        let powerRating: String = {
                            if !vdo.vbusThroughCable { return "No VBUS (data / optical only)" }
                            var parts: [String] = []
                            if let a = vdo.maxCurrentA { parts.append("\(a)A") }
                            if let v = vdo.maxVoltageV {
                                if let w = vdo.maxPowerW {
                                    parts.append(vdo.eprCapable ? "\(v)V (\(w)W EPR)" : "\(v)V (\(w)W)")
                                } else {
                                    parts.append("\(v)V")
                                }
                            } else if vdo.eprCapable {
                                parts.append("EPR 240W")
                            }
                            return parts.isEmpty ? Format.dash : parts.joined(separator: " · ")
                        }()
                        Row("Power Rating", powerRating)

                        if let usbSpeed = vdo.usbSpeed {
                            Row("Max Data Speed", usbSpeed)
                        }
                        if vdo.hwVersion != 0 || vdo.fwVersion != 0 {
                            Row("Hardware / Firmware", "HW \(vdo.hwVersion) / FW \(vdo.fwVersion)")
                        }
                    } else if let summary = port.cableSummary {
                        Row("Cable", summary)
                    } else {
                        Row("Status", "No eMarker Detected",
                            note: "VCONN active — standard 3A / USB 2.0 cable without eMarker chip")
                    }

                    if port.cableVendorID != nil || port.cableProductID != nil {
                        let legalNote: String? = {
                            guard let reg = port.cableVendorRegisteredName, reg != port.cableVendorName else { return nil }
                            return reg
                        }()
                        let idNotes = [
                            legalNote,
                            port.cableBCDDevice.map { "bcdDevice \(Format.hex16($0))" },
                            port.cableCertStatXID.map { "XID \(String(format: "0x%08X", $0))" },
                        ].compactMap { $0 }
                        Row("Cable VID / PID",
                            "\(Format.hex16(port.cableVendorID))\(port.cableVendorName.map { " (\($0))" } ?? "") / \(Format.hex16(port.cableProductID))",
                            note: idNotes.isEmpty ? nil : idNotes.joined(separator: " · "))
                    }
                }
            }
        }
    }

    private func cableDetailNotes(vdo: PDCableVDO?, vendorID: Int?, productID: Int?,
                                  vendorName: String?, registeredName: String?,
                                  specRev: Int?, hasSOPDoublePrime: Bool) -> [String] {
        var parts: [String] = []
        if let vid = vendorID {
            var id = "VID \(Format.hex16(vid))"
            if let vn = vendorName { id += " (\(vn))" }
            if let pid = productID { id += " PID \(Format.hex16(pid))" }
            parts.append(id)
        }
        if let reg = registeredName, reg != vendorName {
            parts.append(reg)
        }
        if let rev = Format.pdRevision(specRev) {
            parts.append("PD \(rev)")
        }
        if let vdo {
            if let conn = vdo.connectorType { parts.append(conn) }
            if vdo.hwVersion != 0 || vdo.fwVersion != 0 {
                parts.append("HW \(vdo.hwVersion) / FW \(vdo.fwVersion)")
            }
        }
        if hasSOPDoublePrime {
            parts.append("SOP'' far-end")
        }
        return parts
    }

    @ViewBuilder
    private func allPortsSection(ports: [PortSummary]) -> some View {
        if !ports.isEmpty {
            Section("Physical Ports") {
                PortsTable(ports: ports)
            }
        }
    }

    private func capabilityTags(for c: ChargerInfo) -> [String] {
        var tags: [String] = []
        if let flags = c.sourceFlags {
            tags.append(contentsOf: flags.labels)
        }
        if c.externallyPowered == true, !tags.contains("Unconstrained Power") {
            tags.append("Externally Powered")
        }
        if c.dualRolePower == true, !tags.contains("Dual-Role Power") {
            tags.append("Dual-Role Power")
        }
        if let id = c.partnerIdentity {
            if id.usbHostCapable { tags.append("USB Host") }
            if id.usbDeviceCapable { tags.append("USB Device") }
            if id.modalOperation { tags.append("Alt Modes") }
        }
        return tags
    }
}

private struct ProfileTable: View {
    let profiles: [PDObject]
    let positions: [Int]
    let active: Int?

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
            GridRow {
                Text("Slot")
                Text("Type")
                Text("Spec")
                Text("Max Power").gridColumnAlignment(.trailing)
                Text("Status")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Divider()
            ForEach(Array(profiles.enumerated()), id: \.offset) { i, p in
                let slot = i < positions.count ? positions[i] : i + 1
                let status: String = {
                    var parts: [String] = []
                    if i == active { parts.append("Active ✓") }
                    if case let .pps(_, _, _, limited) = p, limited { parts.append("Power Limited") }
                    return parts.joined(separator: " · ")
                }()
                GridRow {
                    Text("#\(slot)")
                    Text(p.kindName)
                    Text(p.summary)
                    Text(p.maxPowerMW.map { Format.watts(Double($0) / 1000, decimals: 0) } ?? Format.dash)
                    Text(status)
                        .foregroundStyle(i == active ? Palette.battery : .secondary)
                }
                .monospacedDigit()
                .fontWeight(i == active ? .semibold : .regular)
            }
        }
        .textSelection(.enabled)
    }
}

private struct PortsTable: View {
    let ports: [PortSummary]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
            GridRow {
                Text("Port")
                Text("State")
                Text("CC")
                Text("Device")
                Text("Cable")
                Text("Events").gridColumnAlignment(.trailing)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Divider()
            ForEach(ports) { port in
                let stateText: String = {
                    if port.isActivePower {
                        if let mw = port.maxPowerMW {
                            return "Power In · \(Format.watts(Double(mw) / 1000, decimals: 0))"
                        }
                        return "Power In"
                    }
                    if port.isPowerOut {
                        if let mw = port.powerOutLiveMW, mw > 0 {
                            return "Power Out · \(Format.watts(Double(mw) / 1000))"
                        }
                        if let mw = port.powerOutConfiguredMW, mw > 0 {
                            return "Power Out · \(Format.watts(Double(mw) / 1000, decimals: 0)) cap"
                        }
                        return "Power Out"
                    }
                    return port.isConnected ? "Connected" : "Idle"
                }()
                let deviceText: String = {
                    if let name = port.deviceName, !name.isEmpty { return name }
                    guard let vid = port.vendorID else { return Format.dash }
                    let v = port.vendorName ?? Format.hex16(vid)
                    if let pid = port.productID { return "\(v) (\(Format.hex16(pid)))" }
                    return v
                }()
                let cableText = port.cableCompactSummary ?? Format.dash
                let eventsText = (port.connectionCount ?? port.attachCount).map(String.init) ?? Format.dash
                let stateColor: Color = port.isActivePower ? Palette.battery : (port.isPowerOut ? Palette.charger : .secondary)
                GridRow {
                    Text(port.name).lineLimit(1)
                    Text(stateText)
                        .lineLimit(1)
                        .foregroundStyle(stateColor)
                    Text(port.orientationText ?? Format.dash)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                    Text(deviceText)
                        .lineLimit(1)
                        .foregroundStyle(port.isConnected ? .primary : .secondary)
                    Text(cableText)
                        .lineLimit(1)
                        .foregroundStyle(port.cableCompactSummary != nil && port.cableCompactSummary != "No eMarker" ? .primary : .secondary)
                    Text(eventsText)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                }
                .monospacedDigit()
                .fontWeight((port.isActivePower || port.isPowerOut) ? .semibold : .regular)
            }
        }
        .textSelection(.enabled)
    }
}

// MARK: - Battery

struct BatterySection: View {
    let snapshot: Snapshot
    let appleReportTime: Date?

    var body: some View {
        let s = snapshot
        Group {
            if let b = s.battery, b.isInstalled {
                let live = s.live
                let apple = s.apple
                Form {
                    Section("Charge") {
                        Row("Displayed Charge", Format.percent(s.displayPercent), note: "Percentage shown by macOS")
                        Row("True Charge", Format.percent(live?.stateOfChargePercent ?? b.trueChargePercent),
                            note: "Remaining capacity ÷ full charge capacity")
                        Row("Remaining", "\(Format.mAh(b.rawCurrentMAh)) · \(live?.remainingWh.map { "~\(Format.wattHours($0))" } ?? Format.dash)")
                    }
                    Section("Health") {
                        Row("Apple Maximum Capacity", Format.percent(apple?.maxCapacityPercent),
                            note: apple == nil ? "Loading…" : "Matches System Settings › Battery")
                        Row("Measured Health", Format.percent(b.measuredHealthPercent, decimals: 1),
                            note: "Full \(Format.mAh(b.fullChargeMAh)) ÷ Design \(Format.mAh(b.designMAh))")
                        Row("Nominal Health", Format.percent(b.nominalHealthPercent, decimals: 1),
                            note: "Nominal \(Format.mAh(b.nominalMAh)) ÷ Design \(Format.mAh(b.designMAh))")
                        Row("Cycle Count", "\(b.cycleCount.map(String.init) ?? Format.dash) / \(b.designCycleCount.map(String.init) ?? Format.dash)",
                            note: "Current / Design limit")
                        Row("Condition", Format.conditionText(apple?.condition))
                    }
                    Section("Sensors") {
                        Row("Temperature", live.map { $0.batteryTempsC.map { Format.celsius($0) }.joined(separator: " / ") }.flatMap { $0.isEmpty ? nil : $0 } ?? Format.dash)
                        if let cells = live?.cellVoltages, !cells.isEmpty {
                            ForEach(Array(cells.enumerated()), id: \.offset) { i, v in
                                Row("Cell \(i + 1)", String(format: "%.3f V", v))
                            }
                            Row("Cell Imbalance", live?.cellImbalanceMV.map { "\(Int($0.rounded())) mV" } ?? Format.dash,
                                note: "Difference between highest and lowest cell")
                        }
                        Row("Voltage × Current", "\(Format.volts(live?.batteryV)) × \(Format.amps(live?.batteryA, signed: true))")
                        Row("Battery Power", Format.watts(s.flow.batteryW, signed: true), note: "+ charging, − discharging")
                    }
                    Section("Controller & Serial") {
                        let mfr = b.manufacturerData
                        Row("Gas Gauge", b.deviceName ?? apple?.deviceName ?? Format.dash)
                        if let vendor = mfr?.cellVendor {
                            Row("Cell Vendor", vendor)
                        }
                        Row("Serial Number", b.serial ?? apple?.serial ?? Format.dash)
                        Row("Firmware / Hardware / Cell Rev",
                            "\(apple?.firmwareVersion ?? mfr?.firmwareVersionHex ?? Format.dash) / \(apple?.hardwareRevision ?? mfr?.hardwareRevisionHex ?? Format.dash) / \(apple?.cellRevision ?? mfr?.cellRevisionHex ?? Format.dash)")
                    }
                    Section("Charging Status") {
                        Row("External Power", Format.bool(b.externalConnected))
                        Row("Charging", Format.bool(b.isCharging))
                        Row("Fully Charged", Format.bool(b.fullyCharged))
                        if let opt = s.powerSource?.optimizedChargingEngaged { Row("Optimized Charging", Format.bool(opt)) }
                        Row("Low Power Mode", Format.bool(s.powerSource?.lowPowerMode))
                        Row("Not Charging Reason", Format.notChargingReason(b.notChargingReason),
                            note: b.notChargingReason.flatMap { $0 != 0 ? Format.hex($0) : nil })
                        Row("Slow Charging Reason", Format.slowChargingReason(b.slowChargingReason),
                            note: b.slowChargingReason.flatMap { $0 != 0 ? Format.hex($0) : nil })
                    }
                    Section("Timestamps") {
                        Row("Battery Controller", Format.clock(b.updateTime))
                        Row("system_profiler", Format.clock(appleReportTime))
                    }
                }
                .formStyle(.grouped)
            } else {
                ContentUnavailableView("No Battery Detected", systemImage: "battery.0percent",
                                       description: Text("No built-in battery was reported by the system."))
            }
        }
        .navigationTitle("Battery")
    }
}

// MARK: - Health trend

struct HealthSection: View {
    let records: [HealthRecord]
    let logError: String?

    private struct Point: Identifiable {
        let id: String
        let date: Date
        let series: String
        let value: Double
    }

    private static let measuredName = "Measured (Full ÷ Design)"
    private static let appleName = "Apple Maximum Capacity"

    var body: some View {
        let points = Self.points(records)
        Form {
            Section {
                if Set(records.map(\.date)).count >= 2 {
                    Chart(points) { p in
                        LineMark(x: .value("Date", p.date, unit: .day), y: .value("%", p.value), series: .value("Metric", p.series))
                            .foregroundStyle(p.series == Self.appleName ? Palette.charger : Palette.system)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        PointMark(x: .value("Date", p.date, unit: .day), y: .value("%", p.value))
                            .foregroundStyle(p.series == Self.appleName ? Palette.charger : Palette.system)
                            .symbolSize(30)
                    }
                    .chartLegend(.hidden)
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxis {
                        AxisMarks(position: .leading) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Palette.grid)
                            AxisValueLabel()
                        }
                    }
                    .frame(height: 220)
                    HStack(spacing: 14) {
                        legend(Self.measuredName, Palette.system, records.last?.measuredHealthPercent)
                        legend(Self.appleName, Palette.charger, records.last?.appleMaxCapacityPercent.map(Double.init))
                    }
                } else {
                    Text("Recorded once per day. The chart appears after two days of data.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Health (%)")
            }
            Section("History") {
                if records.isEmpty {
                    Text("No records yet").foregroundStyle(.secondary)
                } else {
                    Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 4) {
                        GridRow {
                            Text("Date").gridColumnAlignment(.leading)
                            Text("Cycles")
                            Text("Full")
                            Text("Nominal")
                            Text("Measured")
                            Text("Apple")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        Divider()
                        ForEach(records.reversed(), id: \.date) { r in
                            GridRow {
                                Text(r.date)
                                Text(r.cycleCount.map(String.init) ?? Format.dash)
                                Text(Format.mAh(r.fullChargeMAh))
                                Text(Format.mAh(r.nominalMAh))
                                Text(Format.percent(r.measuredHealthPercent, decimals: 1))
                                Text(Format.percent(r.appleMaxCapacityPercent))
                            }
                            .monospacedDigit()
                        }
                    }
                    .textSelection(.enabled)
                }
                if let error = logError {
                    Label("Failed to write log: \(error)", systemImage: "exclamationmark.triangle.fill")
                        .labelStyle(WarningLabelStyle())
                        .font(.caption)
                }
                Text(HealthLog.defaultURL.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Health Trend")
    }

    private func legend(_ name: String, _ color: Color, _ value: Double?) -> some View {
        HStack(spacing: 5) {
            LineKey(color: color)
            Text(name).foregroundStyle(.secondary)
            Text(Format.percent(value, decimals: 1)).monospacedDigit()
        }
        .font(.caption)
    }

    private static func points(_ records: [HealthRecord]) -> [Point] {
        let parser = DateFormatter()
        parser.calendar = Calendar(identifier: .gregorian)
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        var out: [Point] = []
        for r in records {
            guard let date = parser.date(from: r.date) else { continue }
            if let m = r.measuredHealthPercent {
                out.append(Point(id: "m-\(r.date)", date: date, series: measuredName, value: m))
            }
            if let a = r.appleMaxCapacityPercent {
                out.append(Point(id: "a-\(r.date)", date: date, series: appleName, value: Double(a)))
            }
        }
        return out
    }
}

// MARK: - Raw data

private struct RawDataSection: View {
    let monitor: PowerMonitor
    @State private var query = ""
    @State private var smcEntries: [RawEntry] = []

    var body: some View {
        let groups: [(String, BatteryCore.RawDataSection, [RawEntry])] = [
            ("SMC (Live Sensors)", .smc, smcEntries),
            ("IOPS Battery", .iopsBattery, monitor.powerSourceRaw),
            ("IOPS Charger", .iopsCharger, monitor.adapterRaw),
            ("IOPort (USB-C / MagSafe)", .ioPort, monitor.ioPortRaw),
            ("system_profiler Charger", .profiler, monitor.display.apple?.charger?.fields ?? []),
            ("AppleSmartBattery", .registry, monitor.batteryRaw),
        ]
        // A lazy stack rather than List: List's NSTableView logs "reentrant operation in its
        // NSTableView delegate" while measuring these variable-height (wrapping) rows.
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                ForEach(groups, id: \.0) { title, section, entries in
                    let shown = filter(entries, section: section)
                    if !shown.isEmpty {
                        Section {
                            ForEach(shown, id: \.key) { e in
                                HStack(alignment: .firstTextBaseline) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(e.key)
                                            .font(.system(.body, design: .monospaced))
                                        if let desc = e.descriptionText(in: section) {
                                            Text(desc)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer(minLength: 16)
                                    Text(e.value)
                                        .font(.system(.body, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.trailing)
                                }
                                .textSelection(.enabled)
                                .padding(.vertical, 5)
                                Divider()
                            }
                        } header: {
                            Text(title)
                                .font(.headline)
                                .padding(.top, 14)
                                .padding(.bottom, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(.bar)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .searchable(text: $query, prompt: "Search keys, descriptions, or values")
        .toolbar {
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") { reload() }
            }
            ToolbarItem {
                Button("Copy All", systemImage: "doc.on.doc") { copyAll(groups) }
            }
        }
        .task { reload() }
        .navigationTitle("Raw Data")
    }

    private func reload() {
        monitor.refreshSlowSources()
        smcEntries = monitor.smcRawEntries()
    }

    private func filter(_ entries: [RawEntry], section: BatteryCore.RawDataSection) -> [RawEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return entries }
        return entries.filter {
            $0.key.localizedCaseInsensitiveContains(q)
                || $0.value.localizedCaseInsensitiveContains(q)
                || ($0.descriptionText(in: section)?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    private func copyAll(_ groups: [(String, BatteryCore.RawDataSection, [RawEntry])]) {
        let text = groups.map { title, section, entries in
            "== \(title) ==\n" + entries.map { e in
                if let desc = e.descriptionText(in: section) {
                    return "\(e.key) = \(e.value)  # \(desc)"
                }
                return "\(e.key) = \(e.value)"
            }.joined(separator: "\n")
        }.joined(separator: "\n\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
