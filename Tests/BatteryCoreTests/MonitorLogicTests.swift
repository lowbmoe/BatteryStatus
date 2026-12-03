import Foundation
import Testing
@testable import BatteryCore

struct ChargeSessionTests {
    @Test func peakAverageAndEnergy() throws {
        var s = ChargeSession(start: Date())
        s.add(adapterW: 60, batteryW: 36, dt: 0)     // first sample: nothing integrated
        s.add(adapterW: 80, batteryW: 36, dt: 100)   // 100 s × 36 W = 1 Wh, but gap > 10 s → skipped
        for _ in 0..<100 { s.add(adapterW: 70, batteryW: 36, dt: 1) }  // 100 s × 36 W = 1 Wh
        s.add(adapterW: nil, batteryW: -5, dt: 1)    // discharging adds no energy
        #expect(s.peakInputW == 80)
        #expect(abs(try #require(s.averageInputW) - 70.0) < 0.01)
        #expect(abs(s.energyIntoBatteryWh - 1.0) < 1e-9)
    }
}

struct AveragedEstimateTests {
    private func points(_ w: Double, count: Int = 60) -> [HistoryPoint] {
        (0..<count).map { HistoryPoint(time: Date(timeIntervalSince1970: Double($0)), systemW: nil, adapterW: nil, batteryW: w) }
    }

    @Test func dischargingUsesRemainingEnergy() {
        let live = LiveSample(time: Date(), batteryV: 12.0, remainingMAh: 5000, isLive: true)  // 60 Wh
        #expect(PowerMath.averagedEstimateMin(points: points(-15), live: live, battery: nil) == 240)
    }

    @Test func chargingUsesMissingCapacity() {
        var b = BatteryInfo()
        b.fullChargeMAh = 5000
        let live = LiveSample(time: Date(), batteryV: 12.5, remainingMAh: 2500, isLive: true)
        #expect(PowerMath.averagedEstimateMin(points: points(31.25), live: live, battery: b) == 60)
    }

    @Test func needsEnoughSamplesAndNonIdlePower() {
        let live = LiveSample(time: Date(), batteryV: 12.0, remainingMAh: 5000, isLive: true)
        #expect(PowerMath.averagedEstimateMin(points: points(-15, count: 3), live: live, battery: nil) == nil)
        #expect(PowerMath.averagedEstimateMin(points: points(0.1), live: live, battery: nil) == nil)
    }
}
