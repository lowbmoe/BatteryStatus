import BatteryCore
import Charts
import SwiftUI

/// 24-hour battery-percentage chart (`0–100%`) distinguishing:
/// - **Active · On Battery**: solid blue (`Palette.system`), turning amber (`Palette.warning`) at ≤ 20%
/// - **Active · Charging**: solid green (`Palette.battery`) over a subtle green charging span
/// - **Active · Plugged Hold**: solid orange (`Palette.charger`)
/// - **Asleep / Unused · Battery**: dashed neutral gray (`Palette.neutral`) over a quiet sleep span
/// - **Asleep / Unused · Charging**: dashed green (`Palette.battery`) following a Li-ion CC/CV taper + plateau
struct BatteryLevelChart: View {
    let timeline: ChargeTimeline
    let window: ClosedRange<Date>
    var compact = false

    @State private var selectedTime: Date?

    private struct StyledRun: Identifiable {
        let id: String
        let color: Color
        let dashed: Bool
        let areaOpacity: Double
        let points: [(time: Date, pct: Double)]
    }

    var body: some View {
        let runs = Self.buildRuns(timeline.points)
        let x = HistoryMath.timeTicks(from: window.lowerBound, to: window.upperBound, maxTicks: compact ? 4 : 6)
        let yTicks: [Double] = compact ? [0, 50, 100] : [0, 25, 50, 75, 100]
        let showLowGuide = (timeline.summary.minPercent ?? 100) <= 25

        Chart {
            ForEach(timeline.bands) { band in
                RectangleMark(
                    xStart: .value("Start", band.start),
                    xEnd: .value("End", band.end),
                    yStart: .value("Lo", 0),
                    yEnd: .value("Hi", 100)
                )
                .foregroundStyle(band.kind == .charging
                                 ? Palette.battery.opacity(0.07)
                                 : Palette.neutral.opacity(0.08))
            }

            if showLowGuide {
                RuleMark(y: .value("Low Battery", 20))
                    .foregroundStyle(Palette.warning.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
            }

            ForEach(runs) { run in
                ForEach(Array(run.points.enumerated()), id: \.offset) { _, pt in
                    AreaMark(
                        x: .value("Time", pt.time),
                        yStart: .value("Zero", 0),
                        yEnd: .value("Level", pt.pct),
                        series: .value("Area", run.id)
                    )
                    .foregroundStyle(run.color.opacity(run.areaOpacity))
                }
                ForEach(Array(run.points.enumerated()), id: \.offset) { _, pt in
                    LineMark(
                        x: .value("Time", pt.time),
                        y: .value("Level", pt.pct),
                        series: .value("Line", run.id)
                    )
                    .foregroundStyle(run.color)
                    .lineStyle(run.dashed
                               ? StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round, dash: [5, 4])
                               : StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                }
            }

            if let point = nearest(to: selectedTime, in: timeline.points) {
                RuleMark(x: .value("Selected", point.time))
                    .foregroundStyle(Palette.baseline)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 2,
                                overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        BatteryLevelTooltip(point: point, referenceNow: window.upperBound)
                    }
            }
        }
        .chartLegend(.hidden)
        .chartXSelection(value: $selectedTime)
        .chartXScale(domain: window)
        .chartYScale(domain: 0...100)
        .chartXAxis {
            AxisMarks(values: x.ticks) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Palette.grid)
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(Format.clock(date, seconds: false))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: yTicks) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Palette.grid)
                AxisValueLabel {
                    if let pct = value.as(Double.self) {
                        Text("\(Int(pct.rounded()))%")
                    }
                }
            }
        }
        .accessibilityLabel("Battery percentage history chart")
    }

    private func nearest(to time: Date?, in list: [ChargeCurvePoint]) -> ChargeCurvePoint? {
        guard let time, !list.isEmpty else { return nil }
        return list.min { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }
    }

    // MARK: - Segment Styling & 20% Low-Battery Split

    private static func buildRuns(_ points: [ChargeCurvePoint]) -> [StyledRun] {
        guard points.count >= 2 else { return [] }
        // Group contiguous points sharing `segmentID`.
        var groups: [[ChargeCurvePoint]] = []
        for p in points {
            if groups.last?.first?.segmentID == p.segmentID {
                groups[groups.count - 1].append(p)
            } else {
                groups.append([p])
            }
        }

        var runs: [StyledRun] = []
        for group in groups where group.count >= 2 {
            let regime = group[0].regime
            if regime == .activeBattery {
                runs.append(contentsOf: splitActiveBatteryAtLowThreshold(group, threshold: 20.0))
            } else {
                let style = visualStyle(for: regime, lowBattery: false)
                runs.append(StyledRun(
                    id: "seg-\(group[0].segmentID)",
                    color: style.color,
                    dashed: style.dashed,
                    areaOpacity: style.areaOpacity,
                    points: group.map { ($0.time, $0.percent) }
                ))
            }
        }
        return runs
    }

    /// Splits an active on-battery discharge run cleanly at `20%` so low-battery segments turn amber.
    private static func splitActiveBatteryAtLowThreshold(_ group: [ChargeCurvePoint],
                                                         threshold: Double) -> [StyledRun] {
        var expanded: [(time: Date, pct: Double)] = []
        for pt in group {
            if let prev = expanded.last,
               (prev.pct > threshold && pt.percent < threshold) || (prev.pct < threshold && pt.percent > threshold) {
                let frac = (prev.pct - threshold) / (prev.pct - pt.percent)
                let dt = pt.time.timeIntervalSince(prev.time)
                expanded.append((prev.time.addingTimeInterval(dt * frac), threshold))
            }
            expanded.append((pt.time, pt.percent))
        }

        guard expanded.count >= 2 else { return [] }

        var out: [StyledRun] = []
        var subIdx = 0
        var curLow: Bool?
        var buf: [(time: Date, pct: Double)] = []

        func flush() {
            guard buf.count >= 2, let isLow = curLow else { buf.removeAll(); return }
            let style = visualStyle(for: .activeBattery, lowBattery: isLow)
            out.append(StyledRun(id: "seg-\(group[0].segmentID)-\(subIdx)",
                                 color: style.color, dashed: style.dashed,
                                 areaOpacity: style.areaOpacity, points: buf))
            subIdx += 1
            buf.removeAll()
        }

        for k in 0..<(expanded.count - 1) {
            let a = expanded[k]
            let b = expanded[k + 1]
            let edgeLow = max(a.pct, b.pct) <= threshold
            if curLow != edgeLow {
                flush()
                curLow = edgeLow
                buf = [a, b]
            } else {
                buf.append(b)
            }
        }
        flush()
        return out
    }

    static func visualStyle(for regime: ChargeRegime, lowBattery: Bool) -> (color: Color, dashed: Bool, areaOpacity: Double) {
        switch regime {
        case .activeBattery:
            return lowBattery
                ? (Palette.warning, false, 0.20)
                : (Palette.system, false, 0.14)
        case .activeCharging:
            return (Palette.battery, false, 0.22)
        case .activePluggedIdle:
            return (Palette.charger, false, 0.12)
        case .inactiveBattery:
            return (Palette.neutral, true, 0.05)
        case .inactiveCharging:
            return (Palette.battery, true, 0.11)
        case .inactivePluggedIdle:
            return (Palette.charger, true, 0.06)
        }
    }
}

/// Dashed swatch key for sleep / unused series in legends and tooltips.
struct DashedLineKey: View {
    let color: Color

    var body: some View {
        HStack(spacing: 2) {
            Capsule().fill(color).frame(width: 5, height: 2.5)
            Capsule().fill(color).frame(width: 5, height: 2.5)
        }
        .frame(width: 12, height: 3)
    }
}

struct BatteryLevelTooltip: View {
    let point: ChargeCurvePoint
    let referenceNow: Date

    var body: some View {
        let lowBat = point.regime == .activeBattery && point.percent <= 20
        let style = BatteryLevelChart.visualStyle(for: point.regime, lowBattery: lowBat)
        VStack(alignment: .leading, spacing: 3) {
            Text(Self.timestampText(point.time, now: referenceNow))
                .font(.caption2)
                .foregroundStyle(.secondary)
            HStack(spacing: 5) {
                if style.dashed {
                    DashedLineKey(color: style.color)
                } else {
                    LineKey(color: style.color)
                }
                Text("\(Int(point.percent.rounded()))%")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                if point.isEstimated && point.regime.isCharging {
                    Text("CC/CV est.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 5) {
                Text(point.regime.title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if let rate = point.ratePerHour, abs(rate) >= 0.2 {
                    Text(Self.rateText(rate))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.1)))
    }

    static func rateText(_ ratePerHour: Double) -> String {
        if abs(ratePerHour) < 0.05 { return "0.0%/h" }
        let sign = ratePerHour > 0 ? "+" : Format.minus
        return "\(sign)\(String(format: "%.1f", abs(ratePerHour)))%/h"
    }

    private static func timestampText(_ date: Date, now: Date) -> String {
        let cal = Calendar.current
        let clock = Format.clock(date, seconds: false)
        if cal.isDate(date, inSameDayAs: now) {
            return clock
        }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: now),
           cal.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday \(clock)"
        }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.calendar = cal
        df.timeZone = cal.timeZone
        df.dateFormat = "MMM d"
        return "\(df.string(from: date)) \(clock)"
    }
}

struct BatteryLevelLegend: View {
    let timeline: ChargeTimeline
    var compact = false

    private struct Item: Identifiable {
        let id: String
        let title: String
        let color: Color
        let dashed: Bool
    }

    var body: some View {
        HStack(spacing: compact ? 8 : 12) {
            ForEach(items) { item in
                HStack(spacing: 4) {
                    if item.dashed {
                        DashedLineKey(color: item.color)
                    } else {
                        LineKey(color: item.color)
                    }
                    Text(item.title).foregroundStyle(.secondary)
                }
                .font(.caption)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            Spacer(minLength: 0)
            if compact, let lo = timeline.summary.minPercent, let hi = timeline.summary.maxPercent {
                Text("\(lo)%–\(hi)%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private var items: [Item] {
        let present = Set(timeline.points.map(\.regime))
        var out: [Item] = []
        if present.contains(.activeBattery) || present.isEmpty {
            out.append(Item(id: "bat", title: "On Battery", color: Palette.system, dashed: false))
        }
        if present.contains(.activeCharging) || present.contains(.inactiveCharging) {
            let onlySleepChg = !present.contains(.activeCharging) && present.contains(.inactiveCharging)
            out.append(Item(id: "chg", title: "Charging", color: Palette.battery, dashed: onlySleepChg))
        }
        if !compact && (present.contains(.activePluggedIdle) || present.contains(.inactivePluggedIdle)) {
            out.append(Item(id: "hold", title: "Plugged Hold", color: Palette.charger,
                            dashed: !present.contains(.activePluggedIdle)))
        }
        if present.contains(.inactiveBattery) || present.contains(.inactiveCharging) || present.contains(.inactivePluggedIdle) {
            out.append(Item(id: "sleep", title: "Asleep", color: Palette.neutral, dashed: true))
        }
        return out
    }
}
