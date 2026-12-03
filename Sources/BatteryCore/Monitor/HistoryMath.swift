import Foundation

/// Chart helpers for the power history.
public enum HistoryMath {
    /// Averages consecutive points into at most `maxPoints` buckets. Each bucket keeps the
    /// time of its last point; a series with no values in a bucket stays nil there.
    public static func downsample(_ points: [HistoryPoint], maxPoints: Int) -> [HistoryPoint] {
        guard maxPoints > 0, points.count > maxPoints else { return points }
        let size = Int((Double(points.count) / Double(maxPoints)).rounded(.up))
        return stride(from: 0, to: points.count, by: size).map { start in
            let bucket = points[start..<min(start + size, points.count)]
            return HistoryPoint(time: bucket.last!.time,
                                systemW: mean(bucket.compactMap(\.systemW)),
                                adapterW: mean(bucket.compactMap(\.adapterW)),
                                batteryW: mean(bucket.compactMap(\.batteryW)))
        }
    }

    /// Splits one series into continuous runs, breaking where the value is missing or
    /// consecutive samples are more than `maxGap` seconds apart (sleep, unplugged charger).
    public static func segments(_ points: [HistoryPoint], value: KeyPath<HistoryPoint, Double?>,
                                maxGap: TimeInterval) -> [[(time: Date, value: Double)]] {
        var result: [[(time: Date, value: Double)]] = []
        var current: [(time: Date, value: Double)] = []
        for point in points {
            guard let v = point[keyPath: value] else {
                if !current.isEmpty { result.append(current); current = [] }
                continue
            }
            if let last = current.last, point.time.timeIntervalSince(last.time) > maxGap {
                result.append(current)
                current = []
            }
            current.append((point.time, v))
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// One averaged row per calendar minute, oldest first (the chart's table view).
    public static func perMinute(_ points: [HistoryPoint]) -> [HistoryPoint] {
        var order: [Int] = []
        var groups: [Int: [HistoryPoint]] = [:]
        for point in points {
            let minute = Int((point.time.timeIntervalSince1970 / 60).rounded(.down))
            if groups[minute] == nil { order.append(minute) }
            groups[minute, default: []].append(point)
        }
        return order.map { minute in
            let group = groups[minute]!
            return HistoryPoint(time: Date(timeIntervalSince1970: Double(minute) * 60),
                                systemW: mean(group.compactMap(\.systemW)),
                                adapterW: mean(group.compactMap(\.adapterW)),
                                batteryW: mean(group.compactMap(\.batteryW)))
        }
    }

    /// A value-axis range that contains zero and every value, rounded out to a 1/2/2.5/5 × 10ⁿ
    /// step with at most `maxIntervals` intervals and at least `minimumSpan` wide (so idle
    /// noise around 0 W is not blown up to fill the chart).
    public static func niceDomain(_ values: [Double], maxIntervals: Int,
                                  minimumSpan: Double = 10) -> (lower: Double, upper: Double, step: Double) {
        let lo = min(0, values.min() ?? 0)
        let hi = max(0, values.max() ?? 0)
        let intervals = Double(max(maxIntervals, 1))
        let span = max(hi - lo, minimumSpan, 1)
        var magnitude = pow(10, log10(span / intervals).rounded(.down))
        while true {
            for factor in [1.0, 2, 2.5, 5] {
                let step = factor * magnitude
                guard step * intervals >= span else { continue }
                var lower = (lo / step).rounded(.down) * step
                var upper = (hi / step).rounded(.up) * step
                let needed = (minimumSpan / step).rounded(.up) * step
                if upper - lower < needed {
                    if -lower > upper { lower = upper - needed } else { upper = lower + needed }
                }
                if ((upper - lower) / step).rounded() <= intervals { return (lower, upper, step) }
            }
            magnitude *= 10
        }
    }

    /// Time-axis ticks: multiples of a round step (10 s … 4 h) in local time, at most
    /// `maxTicks`, kept `edgeMargin` (fraction of the span) away from both ends so centred
    /// labels are not clipped at the plot edges.
    public static func timeTicks(from start: Date, to end: Date, maxTicks: Int, edgeMargin: Double = 0.08,
                                 timeZone: TimeZone = .current) -> (ticks: [Date], step: TimeInterval) {
        let span = end.timeIntervalSince(start)
        guard span > 0, maxTicks > 0 else { return ([], 60) }
        let offset = Double(timeZone.secondsFromGMT(for: start))
        let lo = start.timeIntervalSince1970 + span * edgeMargin + offset
        let hi = end.timeIntervalSince1970 - span * edgeMargin + offset
        for step in [10.0, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200, 14400] {
            let first = (lo / step).rounded(.up) * step
            guard first <= hi else { continue }
            let ticks = Array(stride(from: first, through: hi, by: step))
            if ticks.count <= maxTicks {
                return (ticks.map { Date(timeIntervalSince1970: $0 - offset) }, step)
            }
        }
        return ([], 3600)
    }

    static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}
