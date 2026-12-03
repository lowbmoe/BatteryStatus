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
