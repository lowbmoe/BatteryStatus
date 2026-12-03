import Foundation
import Testing
@testable import BatteryCore

struct PowerFlowTests {
    @Test func onBattery() {
        let f = PowerFlow.derive(systemW: 15.6, adapterW: 0.0003, batteryW: -15.6, connected: false)
        #expect(f.state == .onBattery)
        #expect(f.adapterW == nil)
        #expect(f.dischargeW == 15.6)
        #expect(f.chargeW == 0)
        #expect(f.otherW == nil)
    }

    @Test func charging() throws {
        let f = PowerFlow.derive(systemW: 18.4, adapterW: 61.3, batteryW: 41.2, connected: true)
        #expect(f.state == .charging)
        #expect(f.chargeW == 41.2)
        let other = try #require(f.otherW)
        #expect(abs(other - 1.7) < 1e-9)
    }

    @Test func pluggedInButIdle() {
        let f = PowerFlow.derive(systemW: 20, adapterW: 20.5, batteryW: 0.2, connected: true)
        #expect(f.state == .acIdle)
    }

    @Test func chargerTooWeakBatteryAssists() throws {
        let f = PowerFlow.derive(systemW: 75, adapterW: 60.2, batteryW: -14.8, connected: true)
        #expect(f.state == .batteryAssist)
        #expect(f.dischargeW == 14.8)
        #expect(abs(try #require(f.otherW)) < 1e-9)
    }

    @Test func connectionInferredFromAdapterPowerWhenUnknown() {
        #expect(PowerFlow.derive(systemW: 10, adapterW: 30, batteryW: 19, connected: nil).state == .charging)
        #expect(PowerFlow.derive(systemW: 10, adapterW: 0, batteryW: -10, connected: nil).state == .onBattery)
        #expect(PowerFlow.derive(systemW: nil, adapterW: nil, batteryW: nil, connected: nil).state == .unknown)
    }

    @Test func thresholdBoundaries() {
        #expect(PowerFlow.derive(systemW: 5, adapterW: 6, batteryW: 0.5, connected: true).state == .acIdle)
        #expect(PowerFlow.derive(systemW: 5, adapterW: 6, batteryW: 0.51, connected: true).state == .charging)
        #expect(PowerFlow.derive(systemW: 5, adapterW: 4, batteryW: -0.51, connected: true).state == .batteryAssist)
    }

    @Test func timeEstimates() {
        #expect(PowerMath.minutesToEmpty(remainingWh: 60, dischargeW: 15) == 240)
        #expect(PowerMath.minutesToEmpty(remainingWh: 60, dischargeW: 0.1) == nil)
        #expect(PowerMath.minutesToEmpty(remainingWh: nil, dischargeW: 15) == nil)
        #expect(PowerMath.minutesToFull(remainingMAh: 2500, fullMAh: 5000, voltageV: 12.5, chargeW: 31.25) == 60)
        #expect(PowerMath.minutesToFull(remainingMAh: 5000, fullMAh: 5000, voltageV: 12.5, chargeW: 31.25) == nil)
    }
}

struct LiveSampleTests {
    @Test func derivedValues() throws {
        let s = LiveSample(time: Date(), batteryV: 12.394, cellVoltages: [4.120, 4.137, 4.137],
                           remainingMAh: 4805, isLive: true)
        #expect(abs(try #require(s.cellImbalanceMV) - 17) < 0.001)
        #expect(abs(try #require(s.remainingWh) - 59.553) < 0.001)
    }

    @Test func averageAndFill() throws {
        let t = Date()
        let a = LiveSample(time: t, systemW: 10, batteryW: -10, isLive: true)
        let b = LiveSample(time: t.addingTimeInterval(1), systemW: 20, batteryW: nil, isLive: true)
        let avg = try #require(LiveSample.average([a, b]))
        #expect(avg.systemW == 15)
        #expect(avg.batteryW == -10)
        #expect(avg.time == b.time)
        let filled = b.filled(from: LiveSample(time: t, batteryW: -7, batteryTempsC: [30], isLive: false))
        #expect(filled.batteryW == -7)
        #expect(filled.batteryTempsC == [30])
        #expect(filled.systemW == 20)
        #expect(filled.isLive)
        #expect(LiveSample.average([]) == nil)
    }
}
