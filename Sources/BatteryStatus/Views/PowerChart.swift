import BatteryCore
import Charts
import SwiftUI

/// Power history chart supporting two user-selectable layouts:
/// - `.flow`: all-positive stacked power flow (≥ 0 W) eliminating mirrored +/- lines.
/// - `.split`: synchronized dual tracks — System/Charger (≥ 0 W) above and signed ±Battery below.
struct PowerChart: View {
    let points: [HistoryPoint]
    /// The time span the x-axis always shows; history fills it from the right.
    let window: ClosedRange<Date>
    var compact = false
    var style: PowerChartStyle = .flow

    private struct ScopedDomain: Equatable {
        let spanSeconds: Int
        let domain: HistoryMath.AxisDomain
    }

    @State private var selectedTime: Date?
    @State private var stabilizedFlowY: ScopedDomain?
    @State private var stabilizedTopY: ScopedDomain?
    @State private var stabilizedBatY: ScopedDomain?

    private struct LinePoint: Identifiable {
        let id: Int
        let color: Color
        let segment: String
        let time: Date
        let value: Double
    }

    private struct BandPoint: Identifiable {
        let id: Int
        let color: Color
        let segment: String
        let time: Date
        let start: Double
        let end: Double
    }

    var body: some View {
        let visible = points.filter { window.contains($0.time) }
        let spanSeconds = Int(window.upperBound.timeIntervalSince(window.lowerBound).rounded())
        let x = HistoryMath.timeTicks(from: window.lowerBound, to: window.upperBound, maxTicks: compact ? 4 : 6)
        switch style {
        case .flow:
            flowChart(visible: visible, x: x, spanSeconds: spanSeconds)
        case .split:
            splitChart(visible: visible, x: x, spanSeconds: spanSeconds)
        }
    }

    // MARK: - Style A: Stacked all-positive Power Flow (≥ 0 W)

    private func flowChart(visible: [HistoryPoint], x: (ticks: [Date], step: TimeInterval), spanSeconds: Int) -> some View {
        let (bands, lines, maxVal) = Self.flowMarks(visible)
        let previousY = stabilizedFlowY?.spanSeconds == spanSeconds ? stabilizedFlowY?.domain : nil
        let y = HistoryMath.stabilizedDomain([0, maxVal], previous: previousY, maxIntervals: compact ? 4 : 6)
        let scopedY = ScopedDomain(spanSeconds: spanSeconds, domain: y)

        return Chart {
            RuleMark(y: .value("Zero", 0))
                .foregroundStyle(Palette.baseline)
                .lineStyle(StrokeStyle(lineWidth: 1))
            ForEach(bands) { b in
                AreaMark(x: .value("Time", b.time),
                         yStart: .value("Start", b.start),
                         yEnd: .value("End", b.end),
                         series: .value("Band", b.segment))
                    .foregroundStyle(b.color)
            }
            ForEach(lines) { l in
                LineMark(x: .value("Time", l.time),
                         y: .value("Power", l.value),
                         series: .value("Line", l.segment))
                    .foregroundStyle(l.color)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let point = nearest(to: selectedTime, in: visible) {
                RuleMark(x: .value("Selected", point.time))
                    .foregroundStyle(Palette.baseline)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 2,
                                overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        ChartTooltip(point: point)
                    }
            }
        }
        .chartLegend(.hidden)
        .chartXSelection(value: $selectedTime)
        .chartXScale(domain: window)
        .chartYScale(domain: y.lower...y.upper)
        .chartXAxis { xAxisMarks(x: x, showLabels: true) }
        .chartYAxis { yAxisMarks(y: y, signed: false) }
        .onChange(of: scopedY, initial: true) { _, next in stabilizedFlowY = next }
        .accessibilityLabel("Power flow chart in watts")
    }

    // MARK: - Style B: Synchronized Split Tracks (System/Charger + ±Battery)

    private func splitChart(visible: [HistoryPoint], x: (ticks: [Date], step: TimeInterval), spanSeconds: Int) -> some View {
        let (topBands, topLines, topMax) = Self.topTrackMarks(visible)
        let previousTopY = stabilizedTopY?.spanSeconds == spanSeconds ? stabilizedTopY?.domain : nil
        let topY = HistoryMath.stabilizedDomain([0, topMax], previous: previousTopY, maxIntervals: compact ? 3 : 4)
        let scopedTopY = ScopedDomain(spanSeconds: spanSeconds, domain: topY)
        let (batAreas, batLines, batValues) = Self.batteryTrackMarks(visible)
        let previousBatY = stabilizedBatY?.spanSeconds == spanSeconds ? stabilizedBatY?.domain : nil
        let batY = HistoryMath.stabilizedDomain(batValues, previous: previousBatY, maxIntervals: compact ? 2 : 4, minimumSpan: 10)
        let scopedBatY = ScopedDomain(spanSeconds: spanSeconds, domain: batY)
        let selected = nearest(to: selectedTime, in: visible)

        return VStack(alignment: .leading, spacing: compact ? 10 : 6) {
            if !compact {
                Text("System & Charger (W)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Chart {
                RuleMark(y: .value("Zero", 0))
                    .foregroundStyle(Palette.baseline)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                ForEach(topBands) { b in
                    AreaMark(x: .value("Time", b.time),
                             yStart: .value("Start", b.start),
                             yEnd: .value("End", b.end),
                             series: .value("Band", b.segment))
                        .foregroundStyle(b.color)
                }
                ForEach(topLines) { l in
                    LineMark(x: .value("Time", l.time),
                             y: .value("Power", l.value),
                             series: .value("Line", l.segment))
                        .foregroundStyle(l.color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                if let point = selected {
                    RuleMark(x: .value("Selected", point.time))
                        .foregroundStyle(Palette.baseline)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .annotation(position: .top, spacing: 2,
                                    overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            ChartTooltip(point: point)
                        }
                }
            }
            .chartLegend(.hidden)
            .chartXSelection(value: $selectedTime)
            .chartXScale(domain: window)
            .chartYScale(domain: topY.lower...topY.upper)
            .chartXAxis { xAxisMarks(x: x, showLabels: false) }
            .chartYAxis { yAxisMarks(y: topY, signed: false) }
            .frame(height: compact ? 58 : 132)

            if !compact {
                Text("Battery (+ charge / − drain)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            Chart {
                RuleMark(y: .value("Zero", 0))
                    .foregroundStyle(Palette.baseline)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                ForEach(batAreas) { b in
                    AreaMark(x: .value("Time", b.time),
                             yStart: .value("Start", b.start),
                             yEnd: .value("End", b.end),
                             series: .value("BatArea", b.segment))
                        .foregroundStyle(b.color)
                }
                ForEach(batLines) { l in
                    LineMark(x: .value("Time", l.time),
                             y: .value("Power", l.value),
                             series: .value("BatLine", l.segment))
                        .foregroundStyle(l.color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                if let point = selected {
                    RuleMark(x: .value("Selected", point.time))
                        .foregroundStyle(Palette.baseline)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                }
            }
            .chartLegend(.hidden)
            .chartXSelection(value: $selectedTime)
            .chartXScale(domain: window)
            .chartYScale(domain: batY.lower...batY.upper)
            .chartXAxis { xAxisMarks(x: x, showLabels: true) }
            .chartYAxis { yAxisMarks(y: batY, signed: true) }
            .frame(height: compact ? 50 : 102)
        }
        .onChange(of: scopedTopY, initial: true) { _, next in stabilizedTopY = next }
        .onChange(of: scopedBatY, initial: true) { _, next in stabilizedBatY = next }
        .accessibilityLabel("Split power chart in watts")
    }

    // MARK: - Shared Axis Builders

    @AxisContentBuilder
    private func xAxisMarks(x: (ticks: [Date], step: TimeInterval), showLabels: Bool) -> some AxisContent {
        AxisMarks(values: x.ticks) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Palette.grid)
            if showLabels {
                AxisValueLabel {
                    if let date = value.as(Date.self) { Text(Format.clock(date, seconds: x.step < 60)) }
                }
            }
        }
    }

    @AxisContentBuilder
    private func yAxisMarks(y: HistoryMath.AxisDomain, signed: Bool) -> some AxisContent {
        AxisMarks(position: .leading, values: Array(stride(from: y.lower, through: y.upper, by: y.step))) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Palette.grid)
            AxisValueLabel {
                if let w = value.as(Double.self) {
                    Text(Self.axisLabel(w, signed: signed))
                }
            }
        }
    }

    private static func axisLabel(_ w: Double, signed: Bool) -> String {
        if abs(w) < 0.05 { return "0" }
        let body = abs(w) == abs(w).rounded() ? "\(Int(abs(w)))" : String(format: "%.1f", abs(w))
        if w < 0 { return Format.minus + body }
        return (signed ? "+" : "") + body
    }

    private func nearest(to time: Date?, in list: [HistoryPoint]) -> HistoryPoint? {
        guard let time, !list.isEmpty else { return nil }
        return list.min { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }
    }

    // MARK: - Data Preparation

    private static func gapLimit(for points: [HistoryPoint]) -> TimeInterval {
        guard points.count >= 2 else { return 5 }
        let span = points.last!.time.timeIntervalSince(points.first!.time)
        return max(5, span / Double(points.count - 1) * 3)
    }

    private static func splitByGap(_ points: [HistoryPoint], maxGap: TimeInterval) -> [[HistoryPoint]] {
        var runs: [[HistoryPoint]] = []
        var current: [HistoryPoint] = []
        for p in points {
            if let last = current.last, p.time.timeIntervalSince(last.time) > maxGap {
                if !current.isEmpty { runs.append(current) }
                current = []
            }
            current.append(p)
        }
        if !current.isEmpty { runs.append(current) }
        return runs
    }

    private static func flowMarks(_ points: [HistoryPoint]) -> (bands: [BandPoint], lines: [LinePoint], maxVal: Double) {
        guard points.count >= 2 else { return ([], [], 0) }
        let maxGap = gapLimit(for: points)
        var bands: [BandPoint] = []
        var lines: [LinePoint] = []
        var maxVal: Double = 0

        for (runIdx, run) in splitByGap(points, maxGap: maxGap).enumerated() {
            var bandSeq = 0
            // Emit contiguous runs for each physical flow band so regimes never bleed across gaps.
            func appendBand(kind: String, color: Color, range: (HistoryPoint) -> (Double, Double)?) {
                var active: [(Date, Double, Double)] = []
                func flush() {
                    guard active.count >= 2 else { active.removeAll(); return }
                    let seg = "\(kind)-\(runIdx)-\(bandSeq)"
                    bandSeq += 1
                    for (t, lo, hi) in active {
                        maxVal = max(maxVal, hi)
                        bands.append(BandPoint(id: bands.count, color: color, segment: seg, time: t, start: lo, end: hi))
                    }
                    active.removeAll()
                }
                for p in run {
                    if let (lo, hi) = range(p), hi > lo {
                        active.append((p.time, lo, hi))
                    } else {
                        flush()
                    }
                }
                flush()
            }

            // 1. System base (when not in battery-assist mode): 0 → System
            appendBand(kind: "sys", color: Palette.system.opacity(0.18)) { p in
                guard let sys = p.systemW, sys > 0 else { return nil }
                let chg = p.adapterW ?? 0
                let bat = p.batteryW ?? 0
                let isAssist = chg >= 0.5 && bat < -0.5
                return isAssist ? nil : (0, sys)
            }
            // 2. Charging band stacked on top of System: System → System + Charging
            appendBand(kind: "chg", color: Palette.battery.opacity(0.26)) { p in
                guard let sys = p.systemW, let chg = p.adapterW, chg >= 0.5, let bat = p.batteryW, bat > 0.5 else { return nil }
                return (max(sys, 0), max(sys, 0) + bat)
            }
            // 3. Battery-assist base (Charger contribution): 0 → min(Charger, System)
            appendBand(kind: "ac-base", color: Palette.charger.opacity(0.22)) { p in
                guard let sys = p.systemW, let chg = p.adapterW, chg >= 0.5, let bat = p.batteryW, bat < -0.5 else { return nil }
                return (0, min(chg, max(sys, 0)))
            }
            // 4. Battery-assist top band (Battery making up the shortfall): min(Charger, System) → System
            appendBand(kind: "assist", color: Palette.warning.opacity(0.32)) { p in
                guard let sys = p.systemW, let chg = p.adapterW, chg >= 0.5, let bat = p.batteryW, bat < -0.5 else { return nil }
                let base = min(chg, max(sys, 0))
                return max(sys, 0) > base ? (base, max(sys, 0)) : nil
            }
        }

        // Top-level crisp lines: System (blue) and Charger when connected (orange).
        for (i, run) in HistoryMath.segments(points, value: \.systemW, maxGap: maxGap).enumerated() {
            for entry in run {
                let v = max(entry.value, 0)
                maxVal = max(maxVal, v)
                lines.append(LinePoint(id: lines.count, color: Palette.system, segment: "sys-\(i)", time: entry.time, value: v))
            }
        }
        // Only plot Charger line where adapter input is actually present (≥ 0.5 W).
        var chgSeg = 0
        var activeChg: [(Date, Double)] = []
        func flushChg() {
            guard activeChg.count >= 2 else { activeChg.removeAll(); return }
            let seg = "chg-\(chgSeg)"
            chgSeg += 1
            for (t, v) in activeChg {
                maxVal = max(maxVal, v)
                lines.append(LinePoint(id: lines.count, color: Palette.charger, segment: seg, time: t, value: v))
            }
            activeChg.removeAll()
        }
        for p in points {
            if let last = activeChg.last, p.time.timeIntervalSince(last.0) > maxGap { flushChg() }
            if let chg = p.adapterW, chg >= 0.5 {
                activeChg.append((p.time, chg))
            } else {
                flushChg()
            }
        }
        flushChg()

        return (bands, lines, maxVal)
    }

    private static func topTrackMarks(_ points: [HistoryPoint]) -> (bands: [BandPoint], lines: [LinePoint], maxVal: Double) {
        guard points.count >= 2 else { return ([], [], 0) }
        let maxGap = gapLimit(for: points)
        var bands: [BandPoint] = []
        var lines: [LinePoint] = []
        var maxVal: Double = 0

        for (i, run) in HistoryMath.segments(points, value: \.systemW, maxGap: maxGap).enumerated() {
            for entry in run {
                let v = max(entry.value, 0)
                maxVal = max(maxVal, v)
                bands.append(BandPoint(id: bands.count, color: Palette.system.opacity(0.14), segment: "sys-a-\(i)", time: entry.time, start: 0, end: v))
                lines.append(LinePoint(id: lines.count, color: Palette.system, segment: "sys-l-\(i)", time: entry.time, value: v))
            }
        }
        var chgSeg = 0
        var activeChg: [(Date, Double)] = []
        func flushChg() {
            guard activeChg.count >= 2 else { activeChg.removeAll(); return }
            let seg = "chg-l-\(chgSeg)"
            chgSeg += 1
            for (t, v) in activeChg {
                maxVal = max(maxVal, v)
                lines.append(LinePoint(id: lines.count, color: Palette.charger, segment: seg, time: t, value: v))
            }
            activeChg.removeAll()
        }
        for p in points {
            if let last = activeChg.last, p.time.timeIntervalSince(last.0) > maxGap { flushChg() }
            if let chg = p.adapterW, chg >= 0.5 {
                activeChg.append((p.time, chg))
            } else {
                flushChg()
            }
        }
        flushChg()

        return (bands, lines, maxVal)
    }

    private static func batteryTrackMarks(_ points: [HistoryPoint]) -> (areas: [BandPoint], lines: [LinePoint], values: [Double]) {
        guard points.count >= 2 else { return ([], [], [0]) }
        let maxGap = gapLimit(for: points)
        var areas: [BandPoint] = []
        var lines: [LinePoint] = []
        var values: [Double] = [0]

        for (segIdx, run) in HistoryMath.segments(points, value: \.batteryW, maxGap: maxGap).enumerated() {
            // Insert exact zero-crossing points so green (+) and amber (−) fills meet cleanly at 0 W.
            var expanded: [(time: Date, value: Double)] = []
            for entry in run {
                if let prev = expanded.last, (prev.value < 0 && entry.value > 0) || (prev.value > 0 && entry.value < 0) {
                    let frac = abs(prev.value) / (abs(prev.value) + abs(entry.value))
                    let dt = entry.time.timeIntervalSince(prev.time)
                    expanded.append((prev.time.addingTimeInterval(dt * frac), 0))
                }
                expanded.append(entry)
                values.append(entry.value)
            }

            // Emit clamped positive and negative areas (zero bleed across baseline).
            for entry in expanded {
                areas.append(BandPoint(id: areas.count, color: Palette.battery.opacity(0.28),
                                       segment: "pos-a-\(segIdx)", time: entry.time,
                                       start: 0, end: max(entry.value, 0)))
                areas.append(BandPoint(id: areas.count, color: Palette.warning.opacity(0.28),
                                       segment: "neg-a-\(segIdx)", time: entry.time,
                                       start: min(entry.value, 0), end: 0))
            }

            // Emit sign-colored line segments (green for ≥ 0, amber for < 0) per elementary edge.
            if expanded.count >= 2 {
                var subIdx = 0
                var curPositive: Bool? = nil
                var buf: [(Date, Double)] = []
                func flushLine() {
                    guard buf.count >= 2, let positive = curPositive else { buf.removeAll(); return }
                    let color = positive ? Palette.battery : Palette.warning
                    let seg = "bat-\(segIdx)-\(subIdx)"
                    subIdx += 1
                    for (t, v) in buf {
                        lines.append(LinePoint(id: lines.count, color: color, segment: seg, time: t, value: v))
                    }
                    buf.removeAll()
                }
                for k in 0..<(expanded.count - 1) {
                    let a = expanded[k]
                    let b = expanded[k + 1]
                    let edgePositive = min(a.value, b.value) >= 0
                    if curPositive != edgePositive {
                        flushLine()
                        curPositive = edgePositive
                        buf = [(a.time, a.value), (b.time, b.value)]
                    } else {
                        buf.append((b.time, b.value))
                    }
                }
                flushLine()
            }
        }

        return (areas, lines, values)
    }
}

/// Crosshair readout: values lead, series names follow, keyed with a short line.
struct ChartTooltip: View {
    let point: HistoryPoint

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(Format.clock(point.time))
                .font(.caption2)
                .foregroundStyle(.secondary)
            ForEach(Series.allCases) { series in
                if let v = point[keyPath: series.keyPath] {
                    let color = series == .battery && v < 0 ? Palette.warning : series.color
                    HStack(spacing: 5) {
                        LineKey(color: color)
                        Text(Format.watts(v, signed: series.isSigned)).font(.caption.weight(.semibold)).monospacedDigit()
                        Text(series.name).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.1)))
    }
}

/// Legend that doubles as direct labels: key swatch, name, current value as text.
struct PowerLegend: View {
    let flow: PowerFlow
    let visible: [Series]
    var style: PowerChartStyle = .flow

    private struct Item: Identifiable {
        let id: String
        let name: String
        let color: Color
        let isArea: Bool
        let value: String
    }

    var body: some View {
        HStack(spacing: 10) {
            ForEach(items) { item in
                HStack(spacing: 4) {
                    if item.isArea {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(item.color.opacity(0.45))
                            .overlay(RoundedRectangle(cornerRadius: 2).stroke(item.color, lineWidth: 1))
                            .frame(width: 10, height: 8)
                    } else {
                        LineKey(color: item.color)
                    }
                    Text(item.name).foregroundStyle(.secondary)
                    Text(item.value).monospacedDigit()
                }
                .font(.caption)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var items: [Item] {
        var out: [Item] = []
        if visible.contains(.system) {
            out.append(Item(id: "sys", name: "System", color: Palette.system, isArea: false,
                            value: Format.watts(flow.systemW)))
        }
        if visible.contains(.charger) && (flow.adapterW ?? 0) >= 0.5 {
            out.append(Item(id: "chg", name: "Charger", color: Palette.charger, isArea: false,
                            value: Format.watts(flow.adapterW)))
        }
        if visible.contains(.battery) {
            switch style {
            case .flow:
                switch flow.state {
                case .charging:
                    out.append(Item(id: "bat", name: "Battery", color: Palette.battery, isArea: true,
                                    value: Format.watts(flow.batteryW, signed: true)))
                case .batteryAssist:
                    out.append(Item(id: "bat", name: "Assist", color: Palette.warning, isArea: true,
                                    value: Format.watts(flow.batteryW, signed: true)))
                default:
                    out.append(Item(id: "bat", name: "Battery", color: Palette.battery, isArea: false,
                                    value: Format.watts(flow.batteryW, signed: true)))
                }
            case .split:
                let negative = (flow.batteryW ?? 0) < -0.5
                out.append(Item(id: "bat", name: "Battery", color: negative ? Palette.warning : Palette.battery,
                                isArea: true, value: Format.watts(flow.batteryW, signed: true)))
            }
        }
        return out
    }
}

extension Array where Element == HistoryPoint {
    /// Series that have at least one value in these points.
    var presentSeries: [Series] {
        Series.allCases.filter { s in contains { $0[keyPath: s.keyPath] != nil } }
    }
}
