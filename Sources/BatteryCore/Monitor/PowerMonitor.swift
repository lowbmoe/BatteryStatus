import AppKit
import Foundation
import Observation

/// Rolling power history (1 hour at 1 Hz), kept apart from `PowerMonitor` so views that
/// only show current values do not re-render when the history array changes.
@MainActor
@Observable
public final class PowerHistory {
    public static let capacity = 3600

    public private(set) var points: [HistoryPoint] = []
    @ObservationIgnored private var buffer = RingBuffer<HistoryPoint>(capacity: PowerHistory.capacity)

    public init() {}

    func append(_ point: HistoryPoint) {
        buffer.append(point)
        points = buffer.elements
    }

    public func recent(seconds: TimeInterval, now: Date = Date()) -> [HistoryPoint] {
        let cutoff = now.addingTimeInterval(-seconds)
        guard let firstIndex = points.firstIndex(where: { $0.time >= cutoff }) else { return [] }
        return Array(points[firstIndex...])
    }
}

/// Samples the SMC on a timer, refreshes the slow sources, and publishes snapshots for the UI.
@MainActor
@Observable
public final class PowerMonitor {
    /// Latest raw snapshot.
    public private(set) var snapshot: Snapshot
    /// Snapshot with live values averaged over the smoothing window; use for text.
    public private(set) var display: Snapshot
    public private(set) var session: ChargeSession?
    public private(set) var healthRecords: [HealthRecord] = []
    public private(set) var healthLogError: String?
    public private(set) var chargeEntries: [ChargeEntry] = []
    public private(set) var chargeLogError: String?
    public private(set) var appleReportTime: Date?
    public private(set) var batteryRaw: [RawEntry] = []
    public private(set) var powerSourceRaw: [RawEntry] = []
    public private(set) var adapterRaw: [RawEntry] = []
    public private(set) var ioPortRaw: [RawEntry] = []
    public let smcAvailable: Bool
    public let history = PowerHistory()

    /// Seconds between SMC samples (1, 2 or 5).
    public var sampleInterval: Double {
        didSet { if sampleInterval != oldValue, loopTask != nil { startLoop() } }
    }

    public static let smoothingWindow: TimeInterval = 3
    public static let registryInterval: TimeInterval = 30
    /// Faster registry / IOPort sync interval while one or more USB-C ports are sourcing power.
    public static let activePowerOutRegistryInterval: TimeInterval = 5
    public static let profilerInterval: TimeInterval = 6 * 3600

    private struct PortSignature: Equatable {
        let index: Int
        let plugged: Bool
        let source: Bool
        let pdMW: Int
    }

    @ObservationIgnored private let sampler: LiveSampler
    @ObservationIgnored private let healthLog: HealthLog
    @ObservationIgnored private let chargeLog: ChargeLog
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    @ObservationIgnored private var portFollowUpTask: Task<Void, Never>?
    @ObservationIgnored private var observer: PowerSourceObserver?
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var recentSamples: [LiveSample] = []
    @ObservationIgnored private var localChargeEntries: [ChargeEntry] = []
    @ObservationIgnored private var systemChargeEntries: [ChargeEntry] = []
    @ObservationIgnored private var systemLogRunning = false
    @ObservationIgnored private var lastChargeCompaction = Date()
    @ObservationIgnored private var battery: BatteryInfo?
    @ObservationIgnored private var powerSource: PowerSourceState?
    @ObservationIgnored private var iopsAdapter: AdapterDetails?
    @ObservationIgnored private var ioPorts: [PhysicalPortInfo] = []
    @ObservationIgnored private var portOptions: PortSMCOptions?
    @ObservationIgnored private var livePowerOut: [LivePortPowerOut] = []
    @ObservationIgnored private var lastPortSignature: [PortSignature]?
    @ObservationIgnored private var apple: AppleReport?
    @ObservationIgnored private var lastRegistryRead = Date.distantPast
    @ObservationIgnored private var profilerRunning = false
    @ObservationIgnored private var wasConnected: Bool?
    @ObservationIgnored private var lastSampleTime: Date?

    public init(sampleInterval: Double = 1,
                healthLog: HealthLog = HealthLog(url: HealthLog.defaultURL),
                chargeLog: ChargeLog = ChargeLog(url: ChargeLog.defaultURL)) {
        self.sampleInterval = sampleInterval
        self.healthLog = healthLog
        self.chargeLog = chargeLog
        sampler = LiveSampler()
        smcAvailable = sampler.isAvailable
        let empty = Snapshot(time: Date(), live: nil,
                             flow: PowerFlow(state: .unknown, systemW: nil, adapterW: nil, batteryW: nil),
                             battery: nil, powerSource: nil, charger: .disconnected, apple: nil)
        snapshot = empty
        display = empty
        healthRecords = healthLog.load()
        let loadedCharge = chargeLog.load()
        localChargeEntries = (try? chargeLog.compact(loadedCharge)) ?? loadedCharge
        chargeEntries = localChargeEntries
    }

    // MARK: - Lifecycle

    public func start() {
        guard loopTask == nil else { return }
        observer = PowerSourceObserver { [weak self] in self?.powerSourceChanged() }
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [
            center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let now = Date()
                    self.refreshSlowSources()
                    let snap = Snapshot.build(time: now, smcSample: self.sampler.sample(at: now),
                                              battery: self.battery, powerSource: self.powerSource,
                                              iopsAdapter: self.iopsAdapter, apple: self.apple,
                                              ioPorts: self.ioPorts, portOptions: self.portOptions)
                    self.recordChargeIfNeeded(from: snap, at: now, event: .sleep)
                    self.stopLoop()
                }
            },
            center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let now = Date()
                    self.refreshSlowSources()
                    let snap = Snapshot.build(time: now, smcSample: self.sampler.sample(at: now),
                                              battery: self.battery, powerSource: self.powerSource,
                                              iopsAdapter: self.iopsAdapter, apple: self.apple,
                                              ioPorts: self.ioPorts, portOptions: self.portOptions)
                    self.recordChargeIfNeeded(from: snap, at: now, event: .wake)
                    self.refreshSystemChargeHistory()
                    self.startLoop()
                }
            },
        ]
        refreshSlowSources()
        refreshAppleReport()
        refreshSystemChargeHistory()
        startLoop()
    }

    public func stop() {
        stopLoop()
        observer = nil
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        workspaceObservers = []
    }

    private func startLoop() {
        loopTask?.cancel()
        recentSamples.removeAll()
        lastSampleTime = nil
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.tick()
                try? await Task.sleep(for: .seconds(self.sampleInterval), tolerance: .milliseconds(200))
            }
        }
    }

    private func stopLoop() {
        loopTask?.cancel()
        loopTask = nil
        portFollowUpTask?.cancel()
        portFollowUpTask = nil
    }

    // MARK: - Refreshing

    /// Re-reads the slow sources now (registry, IOPS, adapter details).
    public func refreshSlowSources() {
        if let registry = BatteryRegistryReader.read() {
            battery = registry.info
            batteryRaw = registry.raw
        } else {
            battery = nil
            batteryRaw = []
        }
        let ps = PowerSourcesReader.read()
        powerSource = ps.state
        powerSourceRaw = ps.raw
        let adapter = PowerSourcesReader.adapterDetails()
        iopsAdapter = adapter.details
        adapterRaw = adapter.raw
        let portRead = IOPortReader.read()
        ioPorts = portRead.ports
        ioPortRaw = portRead.raw
        if let activeIdx = ChargerResolver.activePort(battery?.ports ?? [])?.index {
            portOptions = sampler.portOptions(forPortIndex: activeIdx)
        } else {
            portOptions = nil
        }
        lastRegistryRead = Date()
        recordHealth()
    }

    /// Re-reads registry & IOPort state and immediately updates `snapshot` / `display`.
    public func refreshPortsNow() {
        let now = Date()
        refreshSlowSources()
        sampleLivePorts()
        rebuild(now: now, sample: sampler.sample(at: now) ?? snapshot.live, appendHistory: false)
    }

    private func sampleLivePorts() {
        let portCount = max(battery?.ports.count ?? 0, ioPorts.count, 4)
        livePowerOut = sampler.livePowerOut(portCount: portCount)
    }

    private func schedulePortFollowUpRefresh() {
        portFollowUpTask?.cancel()
        portFollowUpTask = Task { [weak self] in
            // USB enumeration (device name) & USB-PD SOP' eMarker discovery settle ~1–2 s after attach.
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.refreshPortsNow()
        }
    }

    /// Runs system_profiler in the background (Apple's maximum capacity, charger fields).
    public func refreshAppleReport() {
        guard !profilerRunning else { return }
        profilerRunning = true
        Task { [weak self] in
            let report = await SystemProfilerReader.fetch()
            guard let self else { return }
            self.profilerRunning = false
            if let report {
                self.apple = report
                self.appleReportTime = Date()
                self.rebuild(now: Date(), sample: self.snapshot.live, appendHistory: false)
                self.recordHealth()
            }
        }
    }

    private func powerSourceChanged() {
        let now = Date()
        refreshSlowSources()
        sampleLivePorts()
        rebuild(now: now, sample: sampler.sample(at: now), appendHistory: false)
        recordChargeIfNeeded(from: snapshot, at: now, event: .sample)
    }

    private func tick() {
        let now = Date()
        sampleLivePorts()
        let sig = livePowerOut.map {
            PortSignature(index: $0.controllerIndex, plugged: $0.isPluggedIn,
                          source: $0.isActiveSource, pdMW: $0.pdPowerMW ?? 0)
        }
        let portChanged = lastPortSignature != nil && sig != lastPortSignature
        lastPortSignature = sig

        let hasActiveOut = livePowerOut.contains(where: \.isActiveSource) || !snapshot.powerOut.isEmpty
        let interval = hasActiveOut ? Self.activePowerOutRegistryInterval : Self.registryInterval
        if portChanged || now.timeIntervalSince(lastRegistryRead) >= interval {
            refreshSlowSources()
            if portChanged {
                schedulePortFollowUpRefresh()
            }
        }
        if let t = appleReportTime, now.timeIntervalSince(t) >= Self.profilerInterval {
            refreshAppleReport()
        }
        rebuild(now: now, sample: sampler.sample(at: now), appendHistory: true)
    }

    private func rebuild(now: Date, sample: LiveSample?, appendHistory: Bool) {
        let raw = Snapshot.build(time: now, smcSample: sample, battery: battery, powerSource: powerSource,
                                 iopsAdapter: iopsAdapter, apple: apple, ioPorts: ioPorts,
                                 portOptions: portOptions, livePowerOut: livePowerOut)
        snapshot = raw

        if let live = raw.live, recentSamples.last?.time != live.time {
            recentSamples.append(live)
        }
        // Keep the samples inside the smoothing window (at least the newest one).
        let window = max(Self.smoothingWindow, sampleInterval)
        recentSamples.removeAll { now.timeIntervalSince($0.time) > window - 0.5 }
        let smoothed = LiveSample.average(recentSamples)
        display = Snapshot.build(time: now, smcSample: smoothed, battery: battery, powerSource: powerSource,
                                 iopsAdapter: iopsAdapter, apple: apple, ioPorts: ioPorts,
                                 portOptions: portOptions, livePowerOut: livePowerOut)

        let connected = raw.charger.connected
        if connected != wasConnected {
            if connected {
                session = ChargeSession(start: now)
                if wasConnected != nil { refreshAppleReport() }  // pick up charger fields
            } else {
                session = nil
            }
            wasConnected = connected
        }

        guard appendHistory else { return }
        let dt = lastSampleTime.map { now.timeIntervalSince($0) } ?? 0
        lastSampleTime = now
        if connected {
            session?.add(adapterW: raw.flow.adapterW, batteryW: raw.flow.batteryW, dt: dt,
                         adapterV: raw.live?.adapterV, adapterA: raw.live?.adapterA)
        }
        history.append(HistoryPoint(time: now, systemW: raw.flow.systemW,
                                    adapterW: raw.flow.adapterW, batteryW: raw.flow.batteryW))
        recordChargeIfNeeded(from: raw, at: now, event: .sample)
    }

    /// Backfills recent 26h sleep / DarkWake / charge checkpoints from macOS `powerd` ASL archives.
    public func refreshSystemChargeHistory() {
        guard !systemLogRunning else { return }
        systemLogRunning = true
        let since = Date().addingTimeInterval(-26 * 3600)
        Task { [weak self] in
            let fetched = await PowerManagementLogReader.fetchRecent(since: since)
            guard let self else { return }
            self.systemLogRunning = false
            self.systemChargeEntries = fetched
            self.chargeEntries = ChargeLog.merge(local: self.localChargeEntries, system: fetched)
        }
    }

    private func recordChargeIfNeeded(from snap: Snapshot, at now: Date, event: ChargePointEvent) {
        guard let pct = snap.displayPercent else { return }
        let plugged = snap.charger.connected || snap.flow.state == .charging
            || snap.flow.state == .acIdle || snap.flow.state == .batteryAssist
        let chg = snap.flow.state == .charging || snap.battery?.isCharging == true
        let truePct = snap.live?.stateOfChargePercent
        let entry = ChargeEntry(time: now, percent: pct, truePercent: truePct,
                                pluggedIn: plugged, charging: chg, event: event)
        guard ChargeLog.shouldRecord(new: entry, last: localChargeEntries.last) else { return }
        localChargeEntries.append(entry)
        do {
            if now.timeIntervalSince(lastChargeCompaction) >= 6 * 3600 {
                localChargeEntries = try chargeLog.compact(localChargeEntries, now: now)
                lastChargeCompaction = now
            } else {
                try chargeLog.append(entry)
            }
            chargeLogError = nil
        } catch {
            chargeLogError = error.localizedDescription
        }
        chargeEntries = ChargeLog.merge(local: localChargeEntries, system: systemChargeEntries)
    }

    private func recordHealth() {
        guard let battery, battery.fullChargeMAh != nil else { return }
        let record = HealthRecord(date: HealthRecord.dayString(Date()), battery: battery, apple: apple)
        do {
            if try healthLog.record(record) { healthRecords = healthLog.load() }
            healthLogError = nil
        } catch {
            healthLogError = error.localizedDescription
        }
    }

    // MARK: - Derived

    /// Estimate from the last 60 s of battery power (complements macOS's own estimate).
    public var averagedEstimateMin: Int? {
        PowerMath.averagedEstimateMin(points: history.recent(seconds: 60), live: snapshot.live, battery: snapshot.battery)
    }

    /// SMC raw values for the diagnostics view.
    public func smcRawEntries() -> [RawEntry] {
        sampler.rawEntries()
    }
}
