#if DEBUG
import AppKit
import BatteryCore
import SwiftUI

/// Developer aid, debug builds only:
///
///     .build/debug/BatteryStatus --render-snapshots <dir>
///
/// waits for a few live samples, draws the panel, every details section, the settings
/// window and the menu bar label to PNG files in light and dark mode, then quits. The
/// charging, full and "charger too weak" states are drawn from synthetic values so their
/// layout can be checked without a charger. The app draws its own views, so this needs no
/// Screen Recording permission.
@MainActor
enum SnapshotRenderer {
    static func scheduleIfRequested(monitor: PowerMonitor) {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--render-snapshots"), i + 1 < args.count else { return }
        let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(8))
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try await renderAll(monitor: monitor, to: dir)
                print("snapshots written to \(dir.path)")
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
            }
            NSApp.terminate(nil)
        }
    }

    private enum RenderError: Error {
        case bitmap(String)
    }

    private static func renderAll(monitor: PowerMonitor, to dir: URL) async throws {
        let live = monitor.display
        let scenarios = Scenario.all(from: live)
        func file(_ name: String) -> URL { dir.appendingPathComponent(name + ".png") }

        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            try await render(PanelView(monitor: monitor), width: 360, dark: dark, to: file("panel-live-\(mode)"))
            for s in scenarios {
                try await render(PanelContent(snapshot: s.snapshot, history: s.history, chargeEntries: s.chargeEntries,
                                              chartStyleOverride: .flow),
                                 width: 360, dark: dark, to: file("panel-\(s.name)-flow-\(mode)"))
                try await render(PanelContent(snapshot: s.snapshot, history: s.history, chargeEntries: s.chargeEntries,
                                              chartStyleOverride: .split),
                                 width: 360, dark: dark, to: file("panel-\(s.name)-split-\(mode)"))
            }
            if let charging = scenarios.first {
                try await render(PanelContent(snapshot: charging.snapshot, history: charging.history,
                                              chargeEntries: charging.chargeEntries, historyModeOverride: .level),
                                 width: 360, dark: dark, to: file("panel-charging-level-\(mode)"))
                try await render(NavigationStack {
                    BatteryLevelSection(monitor: monitor, entriesOverride: charging.chargeEntries,
                                        snapshotOverride: charging.snapshot)
                }, width: 680, height: 760, dark: dark, to: file("details-level-synthetic-\(mode)"))
            }
            for section in DetailSection.allCases {
                try await render(DetailsView(monitor: monitor, initialSection: section, chartStyleOverride: .flow),
                                 width: 820, height: 1000, dark: dark, to: file("details-\(section.rawValue)-\(mode)"))
            }
            try await render(DetailsView(monitor: monitor, initialSection: .live, chartStyleOverride: .split),
                             width: 820, height: 1000, dark: dark, to: file("details-live-split-\(mode)"))
            if let charging = scenarios.first {
                try await render(NavigationStack { ChargerSection(snapshot: charging.snapshot, session: charging.session) },
                                 width: 640, height: 1750, dark: dark, to: file("details-charger-connected-\(mode)"))
            }
            try await render(SettingsView(monitor: monitor), width: 480, dark: dark, to: file("settings-\(mode)"))
            try await render(LabelSheet(columns: [("Live", live)] + scenarios.map { ($0.name, $0.snapshot) }),
                             width: 640, dark: dark, to: file("menubar-labels-\(mode)"))
        }
        try renderStatusItems(to: dir)
    }

    private static func render(_ view: some View, width: CGFloat, height: CGFloat? = nil,
                               dark: Bool, to url: URL) async throws {
        print("render \(url.lastPathComponent)")
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view
            .environment(\.locale, AppLocale.display)
            .frame(width: width, height: height)
            .background(Color(nsColor: .windowBackgroundColor)))
        host.appearance = appearance
        let size = CGSize(width: width, height: height ?? host.fittingSize.height)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        try await Task.sleep(for: .milliseconds(800))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw RenderError.bitmap(url.lastPathComponent)
        }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw RenderError.bitmap(url.lastPathComponent)
        }
        try png.write(to: url)
        window.contentView = nil
    }

    /// The real menu bar item as AppKit drew it in this process, plus a list of windows.
    private static func renderStatusItems(to dir: URL) throws {
        for (n, window) in NSApp.windows.enumerated() {
            let cls = String(describing: type(of: window))
            print("window \(n): \(cls) frame=\(window.frame) visible=\(window.isVisible)")
            guard cls.contains("StatusBar"), let view = window.contentView, view.bounds.width > 0,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("statusitem-\(n).png"))
        }
    }
}

/// Synthetic plugged-in states for layout checks.
private struct Scenario {
    let name: String
    let snapshot: Snapshot
    let history: [HistoryPoint]
    let chargeEntries: [ChargeEntry]
    let session: ChargeSession?

    static func all(from live: Snapshot) -> [Scenario] {
        // PD profiles as published by this Mac's port controller (see USBPDTests).
        var big = ChargerInfo(connected: true)
        big.name = "96W USB-C Power Adapter"
        big.manufacturer = "Apple Inc."
        big.ratedW = 96
        big.adapterDescription = "pd charger"
        big.adapterPowerTier = 2
        big.profiles = [134_320_428, 184_620, 307_500, 410_100, 0xC9A4_2D64].compactMap { USBPD.decodePDO(UInt32($0)) }
        big.profilePositions = [1, 2, 3, 4, 5]
        big.contract = USBPD.decodeRDO(0x4785_79D6, pdos: big.profiles)
        big.rawContractRDO = 0x4785_79D6
        big.sourceFlags = USBPD.decodeSourceFlags(134_320_428)
        big.partnerIdentity = USBPD.decodeIdentityHeader(0x01C0_05AC)
        big.activeProfileIndex = 3
        big.portIndex = 2
        big.portName = "USB-C #3"
        big.plugOrientation = 2
        big.statusPortRole = "Sink"
        big.statusDataRole = "UFP"
        big.statusRegHex = "0x100C901D"
        big.dataStatusRegHex = "0x0000000083"
        big.srcTypes = 7
        big.typeCRpCurrentMA = 3000
        big.brickIDCurrentMA = 1500
        big.pdSpecRevision = 2
        big.vendorID = 0x05AC
        big.productID = 0x1403
        big.bcdDevice = 0x0100
        big.familyCode = Int(Int32(bitPattern: 0xE000_400A))
        big.isWireless = false
        big.portMaxPowerMW = 96_000
        big.sprPDOCount = 4
        big.eprPDOCount = 0
        big.capabilityMismatch = false
        big.fetStatus = 0x0C
        big.pdState = 5
        big.controllerFWVersion = 0x0021_7000
        big.portAttachCount = 4
        big.portDetachCount = 2
        big.portConnectionCount = 58
        big.portPlugEventCount = 120
        big.portHardResetCount = 0
        big.portI2CErrorCount = 0
        big.portOvercurrentCount = 0
        big.portPowerRoleSwaps = 0
        big.portDataRoleSwaps = 0
        big.powerDistribution = PowerDistributionInfo(chargingAllowed: true, inputCurrentMA: 4460,
                                                      inputPowerMW: 89_200, inputVoltageMV: 20_000, ratioPercent: 100)
        big.chargerController = ChargerControllerInfo(isCharging: true, externalChargeCapable: true,
                                                      notChargingReason: 0, slowChargingReason: 0,
                                                      pmuConfigurationMA: 4460, pmuConfiguredMA: 4480,
                                                      timeThermallyLimitedSec: 0)
        big.telemetryEfficiencyLossW = 2.4
        let sampleCableVDO = PDCableVDO(isActive: false, maxCurrentA: 5, maxVoltageV: 50,
                                        eprCapable: true, usbSpeed: "USB4 Gen 3 (40 Gbps)",
                                        latencyText: "~1 m", vbusThroughCable: true,
                                        connectorType: "USB-C")
        let samplePowerOut = [
            PowerOutPortInfo(
                controllerIndex: 1, portNumber: 2, portName: "USB-C #2",
                orientationText: "CC1", portRole: "Source", dataRole: "DFP", vconnActive: true,
                deviceName: "Pixel 11 Pro", manufacturer: "Google",
                vendorID: 0x18D1, productID: 0x4EE1, pdSpecRevision: 2,
                dualRolePower: true, usbSpeed: "USB 3.2 · 10 Gbps",
                configuredVoltageMV: 5000, configuredCurrentMA: 3000, pdPowerMW: 15_000,
                liveVoltageMV: 5180, liveCurrentMA: 1990, livePowerMW: 10_308, filteredPowerMW: 10_290,
                usbWakePoolPowerMW: 2500, vconnCurrentMA: 12, vconnMaxCurrentMA: 330, vconnPowerMW: 60,
                cableVDO: sampleCableVDO, cableVendorID: 0x05AC, cableProductID: 0x7204,
                cableSpecRevision: 2)
        ]
        big.allPorts = [
            PortSummary(controllerIndex: 0, name: "USB-C #1", isActivePower: false, isConnected: false, connectionCount: 51),
            PortSummary(controllerIndex: 1, name: "USB-C #2", isActivePower: false, isConnected: true,
                        isPowerOut: true, powerOutLiveMW: 10_308, powerOutConfiguredMW: 15_000,
                        portRole: "Source", orientationText: "CC1", deviceName: "Pixel 11 Pro",
                        vendorID: 0x18D1, productID: 0x4EE1, cableCompactSummary: sampleCableVDO.badgeSummary,
                        connectionCount: 12),
            PortSummary(controllerIndex: 2, name: "USB-C #3", isActivePower: true, isConnected: true,
                        maxPowerMW: 96_000, orientationText: "CC2", vendorID: 0x05AC, productID: 0x1403, connectionCount: 58),
            PortSummary(controllerIndex: 3, name: "MagSafe 3", isActivePower: false, isConnected: false, connectionCount: 0),
        ]

        // A small 30 W charger: 5V 3A, 9V 3A, 15V 2A, 20V 1.5A, contract on 20V 1.5A.
        var small = ChargerInfo(connected: true)
        small.vendorID = 0x291A
        small.productID = 0x2345
        small.portIndex = 0
        small.portName = "USB-C #1"
        small.plugOrientation = 1
        small.profiles = [102_700, 184_620, 307_400, 409_750].compactMap { USBPD.decodePDO(UInt32($0)) }
        small.profilePositions = [1, 2, 3, 4]
        small.contract = USBPD.decodeRDO(0x4002_5896, pdos: small.profiles)
        small.activeProfileIndex = 3
        small.pdSpecRevision = 2
        small.powerDistribution = PowerDistributionInfo(chargingAllowed: true, inputCurrentMA: 1500,
                                                      inputPowerMW: 30_000, inputVoltageMV: 20_000, ratioPercent: 100)

        return [
            make("charging", live, big, systemW: 18.4, adapterW: 61.3, batteryW: 41.2,
                 percent: 72, charging: true, full: false, toFull: 38, toEmpty: nil, powerOut: samplePowerOut),
            make("full", live, big, systemW: 9.8, adapterW: 10.6, batteryW: 0,
                 percent: 100, charging: false, full: true, toFull: nil, toEmpty: nil),
            make("assist", live, small, systemW: 52.0, adapterW: 29.1, batteryW: -23.4,
                 percent: 64, charging: false, full: false, toFull: nil, toEmpty: 160),
        ]
    }

    private static func make(_ name: String, _ live: Snapshot, _ charger: ChargerInfo,
                             systemW: Double, adapterW: Double, batteryW: Double, percent: Int,
                             charging: Bool, full: Bool, toFull: Int?, toEmpty: Int?,
                             powerOut: [PowerOutPortInfo] = []) -> Scenario {
        let now = live.time
        var sample = live.live ?? LiveSample(time: now, isLive: true)
        let batteryV = sample.batteryV ?? 12.4
        let negotiatedV = Double(charger.contract?.voltageMV ?? 20_000) / 1000
        let adapterV = adapterW > 20 ? negotiatedV - 0.85 : negotiatedV - 0.12
        sample.time = now
        sample.systemW = systemW
        sample.adapterW = adapterW
        sample.adapterV = adapterV
        sample.adapterA = adapterW / adapterV
        sample.batteryW = batteryW
        sample.batteryA = batteryW / batteryV
        sample.chargerTempC = adapterW > 20 ? 52.4 : 34.8
        sample.mainBusVoltageV = batteryV + 0.08
        sample.chargerTargetCurrentA = charging ? 5.04 : nil
        sample.chargerTargetCellVoltageV = charging ? 4.216 : nil
        sample.chargerMaxInputCurrentA = Double(charger.contract?.maxCurrentMA ?? 5000) / 1000
        sample.gaugeRequestedCurrentA = charging ? 7.29 : nil
        sample.gaugeRequestedVoltageV = charging ? 12.81 : nil

        var snapshot = live
        snapshot.live = sample
        snapshot.flow = PowerFlow.derive(systemW: systemW, adapterW: adapterW, batteryW: batteryW, connected: true)
        snapshot.charger = charger
        snapshot.powerOut = powerOut
        snapshot.ports = charger.allPorts
        if var b = snapshot.battery {
            b.externalConnected = true
            b.isCharging = charging
            b.fullyCharged = full
            b.displayPercent = percent
            b.timeToFullMin = toFull
            b.timeToEmptyMin = toEmpty
            snapshot.battery = b
        }
        var ps = snapshot.powerSource ?? PowerSourceState(providingSource: "AC Power", hasBattery: true)
        ps.providingSource = "AC Power"
        ps.isCharging = charging
        ps.currentCapacity = percent
        ps.timeToFullMin = toFull
        ps.timeToEmptyMin = toEmpty
        snapshot.powerSource = ps

        // Ten minutes of history drifting around the target values.
        let history = (0..<600).map { i -> HistoryPoint in
            let t = Double(i)
            let wobble = sin(t / 23) * 2.5 + sin(t / 7) * 0.8
            return HistoryPoint(time: now.addingTimeInterval(t - 600), systemW: systemW + wobble,
                                adapterW: adapterW + wobble * 0.6, batteryW: batteryW - wobble * 0.4)
        }
        var session = ChargeSession(start: now.addingTimeInterval(-1500))
        for p in history {
            let v = adapterV + ((p.adapterW ?? adapterW) < adapterW ? 0.15 : -0.15)
            session.add(adapterW: p.adapterW, batteryW: p.batteryW, dt: 1,
                        adapterV: v, adapterA: (p.adapterW ?? 0) / v)
        }
        let chargeEntries = syntheticChargeHistory(endingAt: now, endPercent: percent, endCharging: charging)
        return Scenario(name: name, snapshot: snapshot, history: history, chargeEntries: chargeEntries, session: session)
    }

    /// Realistic 24-hour trajectory covering:
    /// 1) Evening active battery use (`84% → 58%`)
    /// 2) Overnight lid-closed sleep on battery (`58% → 55%`)
    /// 3) Morning heavy battery drain below 20% (`55% → 14%`)
    /// 4) Unmonitored lid-closed sleep while plugged in (`14% → 100%`, demonstrating CC/CV + hold)
    /// 5) Afternoon active battery use (`100% → 44%`) + current state up to `now`
    private static func syntheticChargeHistory(endingAt now: Date, endPercent: Int, endCharging: Bool) -> [ChargeEntry] {
        func at(_ hoursAgo: Double, _ pct: Int, ac: Bool, chg: Bool, ev: ChargePointEvent = .system) -> ChargeEntry {
            ChargeEntry(time: now.addingTimeInterval(-hoursAgo * 3600), percent: pct,
                        pluggedIn: ac, charging: chg, event: ev)
        }
        return [
            at(24.0, 84, ac: false, chg: false),
            at(22.2, 69, ac: false, chg: false),
            at(20.5, 58, ac: false, chg: false, ev: .sleep),
            at(17.0, 56, ac: false, chg: false, ev: .darkWake),
            at(13.5, 55, ac: false, chg: false, ev: .wake),
            at(12.3, 34, ac: false, chg: false),
            at(11.3, 14, ac: false, chg: false),
            at(11.2, 14, ac: true, chg: true, ev: .sleep),
            at(6.5, 100, ac: true, chg: false, ev: .wake),
            at(5.8, 100, ac: true, chg: false),
            at(5.7, 99, ac: false, chg: false),
            at(4.0, 74, ac: false, chg: false),
            at(2.5, 56, ac: false, chg: false),
            at(1.2, 44, ac: false, chg: false),
            at(1.15, 44, ac: true, chg: endCharging),
            at(0.6, endCharging ? min(endPercent, 60) : endPercent, ac: true, chg: endCharging),
            at(0.0, endPercent, ac: true, chg: endCharging),
        ]
    }
}

/// Every menu bar mode for every state, as SwiftUI lays the label out.
private struct LabelSheet: View {
    let columns: [(String, Snapshot)]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
            GridRow {
                Text("Mode")
                ForEach(columns.indices, id: \.self) { Text(columns[$0].0) }
            }
            .foregroundStyle(.secondary)
            ForEach(MenuBarMode.allCases) { mode in
                GridRow {
                    Text(mode.rawValue).foregroundStyle(.secondary)
                    ForEach(columns.indices, id: \.self) { i in
                        let c = MenuBarLabel.content(columns[i].1, mode: mode, showPercent: mode == .battery)
                        Label(c.text, systemImage: c.symbol).labelStyle(.titleAndIcon).monospacedDigit()
                    }
                }
            }
        }
        .padding()
    }
}
#endif
