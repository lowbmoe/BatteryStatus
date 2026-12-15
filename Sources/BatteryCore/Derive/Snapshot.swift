import Foundation

/// Everything the UI or CLI shows at one moment.
public struct Snapshot: Sendable, Codable, Equatable {
    public var time: Date
    public var live: LiveSample?
    public var flow: PowerFlow
    public var battery: BatteryInfo?
    public var powerSource: PowerSourceState?
    public var charger: ChargerInfo
    /// Ports where the Mac is acting as Power Source (outgoing power) or reading a connected cable eMarker (`SOP'`).
    public var powerOut: [PowerOutPortInfo] = []
    /// Full overview of every physical USB-C / MagSafe port (available even when no charger is connected).
    public var ports: [PortSummary] = []
    public var apple: AppleReport?

    public init(time: Date, live: LiveSample?, flow: PowerFlow, battery: BatteryInfo?,
                powerSource: PowerSourceState?, charger: ChargerInfo, apple: AppleReport?,
                powerOut: [PowerOutPortInfo] = [], ports: [PortSummary] = []) {
        self.time = time
        self.live = live
        self.flow = flow
        self.battery = battery
        self.powerSource = powerSource
        self.charger = charger
        self.powerOut = powerOut
        self.ports = ports
        self.apple = apple
    }

    /// Total live outgoing power across all ports currently sourcing power (W), when non-zero.
    public var totalPowerOutW: Double? {
        let watts = powerOut.compactMap(\.livePowerW)
        guard !watts.isEmpty else { return nil }
        return watts.reduce(0, +)
    }

    /// Whether external power is connected, from the most authoritative source available.
    public static func isConnected(powerSource: PowerSourceState?, battery: BatteryInfo?) -> Bool? {
        if let ps = powerSource, ps.providingSource != nil { return ps.isAC }
        return battery?.externalConnected
    }

    /// Builds a snapshot. Live SMC values win; missing fields fall back to the slow registry telemetry.
    public static func build(time: Date = Date(), smcSample: LiveSample?, battery: BatteryInfo?,
                             powerSource: PowerSourceState?, iopsAdapter: AdapterDetails?,
                             apple: AppleReport?, ioPorts: [PhysicalPortInfo] = [],
                             portOptions: PortSMCOptions? = nil,
                             livePowerOut: [LivePortPowerOut] = []) -> Snapshot {
        let fallback = battery.map { LiveSample.fallback(from: $0, time: time) }
        let live: LiveSample?
        switch (smcSample, fallback) {
        case let (s?, f?): live = s.filled(from: f)
        case let (s?, nil): live = s
        case let (nil, f?): live = f
        case (nil, nil): live = nil
        }
        let connected = isConnected(powerSource: powerSource, battery: battery)
        let flow = PowerFlow.derive(systemW: live?.systemW, adapterW: live?.adapterW,
                                    batteryW: live?.batteryW, connected: connected)
        let charger = ChargerResolver.resolve(connected: connected ?? false, iops: iopsAdapter,
                                              battery: battery, apple: apple, ioPorts: ioPorts,
                                              portOptions: portOptions, livePowerOut: livePowerOut)
        let activeInIdx = charger.connected ? charger.portIndex : nil
        let powerOut = ChargerResolver.resolvePowerOutPorts(battery: battery, ioPorts: ioPorts,
                                                            activePowerInPortIndex: activeInIdx,
                                                            livePowerOut: livePowerOut)
        let ports = charger.allPorts.isEmpty
            ? ChargerResolver.resolvePortSummaries(battery: battery, ioPorts: ioPorts,
                                                   activePowerInPortIndex: activeInIdx,
                                                   livePowerOut: livePowerOut)
            : charger.allPorts
        return Snapshot(time: time, live: live, flow: flow, battery: battery,
                        powerSource: powerSource, charger: charger, apple: apple,
                        powerOut: powerOut, ports: ports)
    }

    /// Minutes to empty / full as macOS estimates them.
    public var systemTimeEstimateMin: Int? {
        switch flow.state {
        case .charging: return powerSource?.timeToFullMin ?? battery?.timeToFullMin
        case .onBattery, .batteryAssist: return powerSource?.timeToEmptyMin ?? battery?.timeToEmptyMin
        default: return nil
        }
    }
}
