import Foundation

/// Everything the UI or CLI shows at one moment.
public struct Snapshot: Sendable, Codable, Equatable {
    public var time: Date
    public var live: LiveSample?
    public var flow: PowerFlow
    public var battery: BatteryInfo?
    public var powerSource: PowerSourceState?
    public var charger: ChargerInfo
    public var apple: AppleReport?

    public init(time: Date, live: LiveSample?, flow: PowerFlow, battery: BatteryInfo?,
                powerSource: PowerSourceState?, charger: ChargerInfo, apple: AppleReport?) {
        self.time = time
        self.live = live
        self.flow = flow
        self.battery = battery
        self.powerSource = powerSource
        self.charger = charger
        self.apple = apple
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
                             portOptions: PortSMCOptions? = nil) -> Snapshot {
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
                                              portOptions: portOptions)
        return Snapshot(time: time, live: live, flow: flow, battery: battery,
                        powerSource: powerSource, charger: charger, apple: apple)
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
