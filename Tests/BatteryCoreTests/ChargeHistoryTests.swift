import Foundation
import Testing
@testable import BatteryCore

@Suite struct ChargeHistoryTests {
    @Test func chargeLogAppendLoadCompactAndCadence() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("charge-log.jsonl")
        let log = ChargeLog(url: url, retention: 86_400)
        let now = Date(timeIntervalSince1970: 1_796_500_000)

        let old = ChargeEntry(time: now.addingTimeInterval(-100_000), percent: 90, pluggedIn: false, charging: false)
        let a = ChargeEntry(time: now.addingTimeInterval(-3600), percent: 80, truePercent: 79.44, pluggedIn: false, charging: false)
        let b = ChargeEntry(time: now.addingTimeInterval(-1800), percent: 72, pluggedIn: true, charging: true)

        try log.append(old)
        try log.append(a)
        try "not valid json\n".data(using: .utf8)!.write(to: url, options: []) // overwrite check avoided below
        // Rewrite with valid + corrupt + valid lines
        let encoder = JSONEncoder()
        let rawLines = [
            String(decoding: try encoder.encode(old), as: UTF8.self),
            "{corrupt-line",
            String(decoding: try encoder.encode(a), as: UTF8.self),
            String(decoding: try encoder.encode(b), as: UTF8.self),
        ].joined(separator: "\n") + "\n"
        try rawLines.write(to: url, atomically: true, encoding: .utf8)

        let loaded = log.load(now: now)
        #expect(loaded.count == 2)
        #expect(loaded[0].percent == 80)
        #expect(loaded[0].truePercent == 79.4)
        #expect(loaded[1].charging == true)

        let compacted = try log.compact([old, a, b], now: now)
        #expect(compacted.count == 2)
        #expect(log.load(now: now) == compacted)

        // Cadence rules
        #expect(ChargeLog.shouldRecord(new: a, last: nil))
        let fiveSecSame = ChargeEntry(time: a.time.addingTimeInterval(5), percent: 80, pluggedIn: false, charging: false)
        #expect(!ChargeLog.shouldRecord(new: fiveSecSame, last: a))
        let plugFlip = ChargeEntry(time: a.time.addingTimeInterval(3), percent: 80, pluggedIn: true, charging: true)
        #expect(ChargeLog.shouldRecord(new: plugFlip, last: a))
        let pctStep = ChargeEntry(time: a.time.addingTimeInterval(15), percent: 79, pluggedIn: false, charging: false)
        #expect(ChargeLog.shouldRecord(new: pctStep, last: a))
        let heartbeat = ChargeEntry(time: a.time.addingTimeInterval(60), percent: 80, pluggedIn: false, charging: false)
        #expect(ChargeLog.shouldRecord(new: heartbeat, last: a))
        let sleepEvent = ChargeEntry(time: a.time.addingTimeInterval(2), percent: 80, pluggedIn: false, charging: false, event: .sleep)
        #expect(ChargeLog.shouldRecord(new: sleepEvent, last: a))
    }

    @Test func aslParserHandlesSleepDarkWakeNestedBracketsAndTruncatedSummaries() {
        let sampleASL = """
        NOTE:  Most system logs have moved to a new logging system.
        [ASLMessageID 1] [Time 1796490719] [Message Summary- [System: No Assertions] Using AC(Charge: 54)] [Action Summary] [com.apple.iokit.domain Assertions]
        [ASLMessageID 2] [Time 1796492000] [Message Summary- [System: PrevIdle PrevDisp DeclUser IntPrevDisp IPushSrvc kCPU kDisp] Using Batt(Charge: 9] [Action Summary] [com.apple.iokit.domain Assertions]
        [ASLMessageID 3] [Time 1796497739] [Message Entering Sleep state due to 'Clamshell Sleep'] [com.apple.iokit.domain Sleep] [batterypercentage 92] [powersource Batt]
        [ASLMessageID 4] [Time 1796498000] [Message DarkWake from Deep Idle] [powersource BATT] [batterypercentage 92] [com.apple.iokit.domain DarkWake]
        [ASLMessageID 5] [Time 1796498010] [Message Summary- [System: DeclUser SRPrevSleep kCPU kDisp] Using Batt(Charge: 91)] [Action Summary] [com.apple.iokit.domain Assertions]
        [ASLMessageID 6] [Time 1796502223] [Message Wake from Deep Idle : due to lid] [batterypercentage 90] [powersource BATT] [com.apple.iokit.domain Wake]
        """

        let entries = PowerManagementLogReader.parseASLOutput(sampleASL)
        // Truncated `Using Batt(Charge: 9` (ID 2) must be rejected!
        #expect(entries.count == 5)
        #expect(entries[0].percent == 54 && entries[0].pluggedIn == true && entries[0].event == .system)
        #expect(entries[1].percent == 92 && entries[1].event == .sleep)
        #expect(entries[2].percent == 92 && entries[2].event == .darkWake)
        // Summary emitted inside a DarkWake before FullWake stays classified as `.darkWake`, not `.system`!
        #expect(entries[3].percent == 91 && entries[3].event == .darkWake)
        #expect(entries[4].percent == 90 && entries[4].event == .wake)
    }

    @Test func cccvCurveRoundTripsAndModelsOvernightSleepChargingWithPlateau() throws {
        // Canonical CC/CV round-trip & realistic MacBook Pro timing
        for pct in [0.0, 20.0, 50.0, 80.0, 90.0, 99.0, 100.0] {
            let mins = ChargeHistoryMath.canonicalChargeMinutes(atPercent: pct)
            let back = ChargeHistoryMath.canonicalChargePercent(atMinutes: mins)
            #expect(abs(back - pct) < 0.05)
        }
        let t50 = ChargeHistoryMath.canonicalChargeMinutes(atPercent: 50)
        let t80 = ChargeHistoryMath.canonicalChargeMinutes(atPercent: 80)
        let t100 = ChargeHistoryMath.canonicalChargeMinutes(atPercent: 100)
        #expect(t50 > 30 && t50 < 45)
        #expect(t80 > 50 && t80 < 65)
        #expect(t100 > 100 && t100 < 130)

        // Overnight scenario:
        // -24h → -20h: active battery 80% → 40% (-10%/h)
        // -20h → -12h (8h): asleep on battery 40% → 36% (-0.5%/h)
        // -12h → -3h (9h): plugged in & lid closed 36% → 100% (should rise via CC/CV in ~1.5h, then plateau at 100%!)
        // -3h → 0h: active battery 100% → 70% (-10%/h)
        let now = Date(timeIntervalSince1970: 1_796_500_000)
        func e(_ hAgo: Double, _ pct: Int, ac: Bool, chg: Bool, ev: ChargePointEvent = .sample) -> ChargeEntry {
            ChargeEntry(time: now.addingTimeInterval(-hAgo * 3600), percent: pct, pluggedIn: ac, charging: chg, event: ev)
        }
        let entries = [
            e(24, 80, ac: false, chg: false, ev: .system),
            e(22, 60, ac: false, chg: false, ev: .system),
            e(20, 40, ac: false, chg: false, ev: .sleep),
            e(12, 36, ac: false, chg: false, ev: .wake),
            e(11.95, 36, ac: true, chg: true, ev: .sleep),
            e(3, 100, ac: true, chg: false, ev: .wake),
            e(2.95, 100, ac: false, chg: false, ev: .system),
            e(1.5, 85, ac: false, chg: false, ev: .system),
            e(0, 70, ac: false, chg: false, ev: .system),
        ]

        let window = now.addingTimeInterval(-86_400)...now
        let timeline = ChargeHistoryMath.buildTimeline(entries: entries, window: window)

        #expect(timeline.summary.minPercent == 36)
        #expect(timeline.summary.maxPercent == 100)
        #expect(timeline.summary.netDeltaPercent == -10)

        // Active vs sleep drain rates separated accurately
        let activeRate = try #require(timeline.summary.activeDrainPerHour)
        let standbyRate = try #require(timeline.summary.standbyDrainPerHour)
        #expect(abs(activeRate - (-10.0)) < 0.3)
        #expect(abs(standbyRate - (-0.5)) < 0.05)

        // Overnight sleep charge must reach 100% hours before wake (-3h), NOT crawl linearly to 100% at -3h!
        let sixHoursAgo = now.addingTimeInterval(-6 * 3600)
        let plateauPoint = try #require(timeline.points.first(where: { $0.time >= sixHoursAgo && $0.time < now.addingTimeInterval(-4 * 3600) }))
        #expect(plateauPoint.percent >= 99.9)
        #expect(plateauPoint.regime == .inactivePluggedIdle)

        // Compact 24h chart X-axis ticks must be non-empty when maxTicks == 4
        let ticks24h = HistoryMath.timeTicks(from: window.lowerBound, to: window.upperBound, maxTicks: 4)
        #expect(!ticks24h.ticks.isEmpty && ticks24h.ticks.count <= 4)
    }

    @Test func activitySegmentsCoalesceAcrossSubMinuteMicroTransients() {
        let base = Date(timeIntervalSince1970: 1_796_500_000)
        // Two 30-min sleep spans split by a 10-second wake/sleep blip with 0% delta:
        let entries = [
            ChargeEntry(time: base, percent: 63, pluggedIn: false, charging: false, event: .sleep),
            ChargeEntry(time: base.addingTimeInterval(1800), percent: 63, pluggedIn: false, charging: false, event: .wake),
            ChargeEntry(time: base.addingTimeInterval(1810), percent: 63, pluggedIn: false, charging: false, event: .sleep),
            ChargeEntry(time: base.addingTimeInterval(3610), percent: 63, pluggedIn: false, charging: false, event: .wake),
        ]
        let timeline = ChargeHistoryMath.buildTimeline(entries: entries, window: base...base.addingTimeInterval(3610))
        #expect(timeline.segments.count == 1)
        #expect(timeline.segments[0].regime == .inactiveBattery)
        #expect(abs(timeline.segments[0].duration - 3610) < 1)
    }
}
