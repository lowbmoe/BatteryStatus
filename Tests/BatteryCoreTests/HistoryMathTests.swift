import Foundation
import Testing
@testable import BatteryCore

struct HistoryMathTests {
    private func p(_ t: Double, _ s: Double?, _ a: Double? = nil, _ b: Double? = nil) -> HistoryPoint {
        HistoryPoint(time: Date(timeIntervalSince1970: t), systemW: s, adapterW: a, batteryW: b)
    }

    @Test func downsampleAveragesBuckets() {
        let points = (0..<10).map { p(Double($0), Double($0), $0 < 5 ? nil : 10, -1) }
        let d = HistoryMath.downsample(points, maxPoints: 5)
        #expect(d.count == 5)
        #expect(d[0].systemW == 0.5)          // (0 + 1) / 2
        #expect(d[0].adapterW == nil)         // no values in bucket
        #expect(d[2].adapterW == 10)          // bucket 4,5: only 5 has a value
        #expect(d[4].systemW == 8.5)
        #expect(d[4].time == Date(timeIntervalSince1970: 9))  // bucket keeps its last time
        #expect(d.allSatisfy { $0.batteryW == -1 })
    }

    @Test func downsampleLeavesShortSeriesAlone() {
        let points = (0..<3).map { p(Double($0), 1) }
        #expect(HistoryMath.downsample(points, maxPoints: 5) == points)
        #expect(HistoryMath.downsample([], maxPoints: 5).isEmpty)
    }

    @Test func downsampleWindowSpanKeepsInteriorBucketsPhaseStable() {
        // 600-second rolling window shifting by 1 s with a spike around 60 W:
        // wall-clock buckets must not flip pairing (and jitter peak values) on odd vs even ticks.
        let base = 1_796_254_000.0
        let series = (0..<601).map { i -> HistoryPoint in
            let w: Double
            switch i {
            case 300: w = 62
            case 301: w = 61
            case 299, 302: w = 57
            default: w = 55
            }
            return p(base + Double(i), w)
        }
        let tickA = HistoryMath.downsample(Array(series[0..<600]), maxPoints: 300, windowSpan: 600)
        let tickB = HistoryMath.downsample(Array(series[1..<601]), maxPoints: 300, windowSpan: 600)

        let maxA = tickA.compactMap(\.systemW).max()
        let maxB = tickB.compactMap(\.systemW).max()
        #expect(maxA == 61.5)
        #expect(maxB == 61.5)
        // All 299 completed interior buckets stay bit-for-bit identical across the 1 s rolling shift.
        #expect(Array(tickB.dropFirst().dropLast()) == Array(tickA.dropFirst()))
    }

    @Test func segmentsBreakOnNilAndTimeGaps() {
        let points = [p(0, nil, 10), p(1, nil, 11), p(2, nil, nil), p(3, nil, 12), p(4, nil, 13), p(20, nil, 14)]
        let segs = HistoryMath.segments(points, value: \.adapterW, maxGap: 5)
        #expect(segs.map(\.count) == [2, 2, 1])
        #expect(segs[1].first?.value == 12)
    }

    @Test func perMinuteRows() {
        let base = 1_796_254_560.0  // a whole minute
        let points = [p(base, 10, nil, -10), p(base + 30, 20, nil, -20), p(base + 60, 30, 40, 5)]
        let rows = HistoryMath.perMinute(points)
        #expect(rows.count == 2)
        #expect(rows[0].systemW == 15)
        #expect(rows[0].batteryW == -15)
        #expect(rows[0].time == Date(timeIntervalSince1970: base))
        #expect(rows[1].adapterW == 40)
    }
}

struct AxisMathTests {
    @Test func niceDomainIncludesZeroAndRoundsOut() {
        let d = HistoryMath.niceDomain([-42, 42], maxIntervals: 4)
        #expect(d.lower == -50 && d.upper == 50 && d.step == 25)

        let charging = HistoryMath.niceDomain([15, 41, 64], maxIntervals: 4)
        #expect(charging.lower == 0 && charging.upper == 80 && charging.step == 20)

        // -26…55 would need 5 intervals of 25, so the step grows to 50.
        let assist = HistoryMath.niceDomain([-26, 55], maxIntervals: 4)
        #expect(assist.lower == -50 && assist.upper == 100 && assist.step == 50)
        #expect((assist.upper - assist.lower) / assist.step <= 4)
    }

    @Test func niceDomainHasAMinimumSpan() {
        let flat = HistoryMath.niceDomain([0, 0], maxIntervals: 4, minimumSpan: 10)
        #expect(flat.lower == 0 && flat.upper >= 10)
        let empty = HistoryMath.niceDomain([], maxIntervals: 4, minimumSpan: 10)
        #expect(empty.lower == 0 && empty.upper >= 10)
        let negative = HistoryMath.niceDomain([-0.4], maxIntervals: 4, minimumSpan: 10)
        #expect(negative.upper == 0 && negative.lower <= -10)
    }

    @Test func stabilizedDomainPreventsBoundaryThrashing() {
        // Opening at 59 W gets headroom (0...80), so 59 W ↔ 62 W never jumps at all.
        let openAt59 = HistoryMath.stabilizedDomain([0, 59], previous: nil, maxIntervals: 4)
        #expect(openAt59 == .init(lower: 0, upper: 80, step: 20))

        // Starting lower (50 W → 0...60), climbing past 96% expands once to 0...80 and stays locked
        // across 59 ↔ 62 ↔ 49 W fluctuations instead of ping-ponging 0...60 ↔ 0...80.
        var cur = HistoryMath.stabilizedDomain([0, 50], previous: nil, maxIntervals: 4)
        #expect(cur == .init(lower: 0, upper: 60, step: 20))
        cur = HistoryMath.stabilizedDomain([0, 57], previous: cur, maxIntervals: 4)
        #expect(cur == .init(lower: 0, upper: 60, step: 20))
        cur = HistoryMath.stabilizedDomain([0, 62], previous: cur, maxIntervals: 4)
        #expect(cur == .init(lower: 0, upper: 80, step: 20))
        for w in [59.0, 61.5, 55.0, 63.0, 49.0, 58.0, 62.0] {
            cur = HistoryMath.stabilizedDomain([0, w], previous: cur, maxIntervals: 4)
            #expect(cur == .init(lower: 0, upper: 80, step: 20))
        }
        // Dropping cleanly below the shrink threshold (≤ 48 W for 0...60) shrinks back smoothly.
        cur = HistoryMath.stabilizedDomain([0, 48], previous: cur, maxIntervals: 4)
        #expect(cur == .init(lower: 0, upper: 60, step: 20))
        // And stays at 0...60 as power bounces moderately below the grow threshold.
        cur = HistoryMath.stabilizedDomain([0, 54], previous: cur, maxIntervals: 4)
        #expect(cur == .init(lower: 0, upper: 60, step: 20))
    }

    @Test func stabilizedDomainMultiStepShrinkAndSignedTrack() {
        // Large drop (e.g. 140 W charger unplugged → 18 W on battery) shrinks immediately rather than getting stuck.
        let high = HistoryMath.AxisDomain(lower: 0, upper: 150, step: 50)
        let afterUnplug = HistoryMath.stabilizedDomain([0, 18], previous: high, maxIntervals: 4)
        #expect(afterUnplug == .init(lower: 0, upper: 30, step: 10))

        // Signed battery track must never accidentally expand one side while testing a shrink on the other.
        let both = HistoryMath.AxisDomain(lower: -40, upper: 40, step: 20)
        let asymmetric = HistoryMath.stabilizedDomain([-35, 10], previous: both, maxIntervals: 4)
        #expect(asymmetric == both)

        // When both sides comfortably fit inside a smaller domain, shrink cleanly.
        let smaller = HistoryMath.stabilizedDomain([-30, 10], previous: both, maxIntervals: 4)
        #expect(smaller == .init(lower: -40, upper: 20, step: 20))

        // When negative side disappears completely, lower collapses back to 0.
        let chargeOnly = HistoryMath.stabilizedDomain([0, 18], previous: both, maxIntervals: 4)
        #expect(chargeOnly == .init(lower: 0, upper: 30, step: 10))
    }

    @Test func timeTicksStayInsideAndAlignToLocalTime() {
        let utc = TimeZone(identifier: "UTC")!
        let start = Date(timeIntervalSince1970: 1_796_254_560 - 600 + 17)  // a 10-minute window, off-grid
        let end = start.addingTimeInterval(600)
        let t = HistoryMath.timeTicks(from: start, to: end, maxTicks: 4, timeZone: utc)
        #expect(t.step == 120)
        #expect(!t.ticks.isEmpty && t.ticks.count <= 4)
        for tick in t.ticks {
            #expect(tick.timeIntervalSince(start) >= 600 * 0.08)
            #expect(end.timeIntervalSince(tick) >= 600 * 0.08)
            #expect(tick.timeIntervalSince1970.truncatingRemainder(dividingBy: 120) == 0)
        }

        // Ticks sit on local wall-clock times, also in a +5:45 zone where UTC multiples would not.
        let nepal = TimeZone(identifier: "Asia/Kathmandu")!
        let hour = HistoryMath.timeTicks(from: start.addingTimeInterval(-3000), to: end, maxTicks: 6, timeZone: nepal)
        #expect(hour.step == 600)
        #expect(!hour.ticks.isEmpty)
        for tick in hour.ticks {
            let local = tick.timeIntervalSince1970 + Double(nepal.secondsFromGMT(for: tick))
            #expect(local.truncatingRemainder(dividingBy: 600) == 0)
            #expect(tick.timeIntervalSince1970.truncatingRemainder(dividingBy: 600) != 0)
        }
    }

    @Test func shortWindowsUseSecondSteps() {
        let start = Date(timeIntervalSince1970: 1_796_254_560)
        let t = HistoryMath.timeTicks(from: start, to: start.addingTimeInterval(40), maxTicks: 4, timeZone: TimeZone(identifier: "UTC")!)
        #expect(t.step == 10)
        #expect(t.ticks.count == 3)  // :10 :20 :30, the edges are excluded
        #expect(HistoryMath.timeTicks(from: start, to: start, maxTicks: 4).ticks.isEmpty)
    }
}
