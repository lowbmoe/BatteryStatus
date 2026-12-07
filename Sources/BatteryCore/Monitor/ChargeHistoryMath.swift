import Foundation

/// Physical / usage regime of an interval on the battery-percentage timeline.
public enum ChargeRegime: String, Sendable, Equatable, CaseIterable {
    /// Awake, discharging on battery.
    case activeBattery
    /// Awake, plugged in and charging.
    case activeCharging
    /// Awake, plugged in and holding charge (e.g. 100% full or 80% hold).
    case activePluggedIdle
    /// Mac asleep or unmonitored while on battery.
    case inactiveBattery
    /// Mac asleep or unmonitored while actively charging.
    case inactiveCharging
    /// Mac asleep or unmonitored while holding charge on AC.
    case inactivePluggedIdle

    public var isInactive: Bool {
        switch self {
        case .inactiveBattery, .inactiveCharging, .inactivePluggedIdle: return true
        case .activeBattery, .activeCharging, .activePluggedIdle: return false
        }
    }

    public var isCharging: Bool {
        self == .activeCharging || self == .inactiveCharging
    }

    public var isPluggedIn: Bool {
        switch self {
        case .activeCharging, .activePluggedIdle, .inactiveCharging, .inactivePluggedIdle: return true
        case .activeBattery, .inactiveBattery: return false
        }
    }

    public var title: String {
        switch self {
        case .activeBattery: return "On Battery"
        case .activeCharging: return "Charging"
        case .activePluggedIdle: return "Plugged In · Hold"
        case .inactiveBattery: return "Asleep · Battery"
        case .inactiveCharging: return "Asleep · Charging"
        case .inactivePluggedIdle: return "Asleep · Plugged In"
        }
    }
}

/// Plotted vertex along the reconstructed battery-percentage curve.
public struct ChargeCurvePoint: Identifiable, Sendable, Equatable {
    public let id: Int
    public let time: Date
    public let percent: Double
    public let regime: ChargeRegime
    /// True when synthesized (e.g. CC/CV charging curve or sleep plateau) rather than directly measured.
    public let isEstimated: Bool
    /// Contiguous segment identifier so SwiftUI Charts keeps distinct regimes separated.
    public let segmentID: Int
    /// Local rate of change in `%/h` when meaningful.
    public let ratePerHour: Double?

    public init(id: Int, time: Date, percent: Double, regime: ChargeRegime,
                isEstimated: Bool, segmentID: Int, ratePerHour: Double? = nil) {
        self.id = id
        self.time = time
        self.percent = percent
        self.regime = regime
        self.isEstimated = isEstimated
        self.segmentID = segmentID
        self.ratePerHour = ratePerHour
    }
}

/// Background highlight band behind the percentage chart.
public struct ChargeSpanBand: Identifiable, Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable {
        case charging
        case inactive
    }

    public let id: Int
    public let start: Date
    public let end: Date
    public let kind: Kind
}

/// Coalesced human-readable activity/charging block for the 24h timeline table.
public struct ChargeActivitySegment: Identifiable, Sendable, Equatable {
    public let id: Int
    public let start: Date
    public let end: Date
    public let regime: ChargeRegime
    public let startPercent: Double
    public let endPercent: Double
    public let containsEstimatedCurve: Bool

    public var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
    public var deltaPercent: Double { endPercent - startPercent }

    public var ratePerHour: Double? {
        guard duration >= 120 else { return nil }
        return deltaPercent / (duration / 3600)
    }
}

/// Aggregate metrics over the visible battery-level window.
public struct ChargeWindowSummary: Sendable, Equatable {
    public var minPercent: Int?
    public var maxPercent: Int?
    public var netDeltaPercent: Int?
    public var activeBatteryDuration: TimeInterval = 0
    public var activeDrainPerHour: Double?
    public var inactiveBatteryDuration: TimeInterval = 0
    public var standbyDrainPerHour: Double?
    public var chargingDuration: TimeInterval = 0
    public var pluggedIdleDuration: TimeInterval = 0

    public init() {}
}

/// Complete reconstructed timeline ready for rendering and tabular display.
public struct ChargeTimeline: Sendable, Equatable {
    public let points: [ChargeCurvePoint]
    public let bands: [ChargeSpanBand]
    public let segments: [ChargeActivitySegment]
    public let summary: ChargeWindowSummary

    public static let empty = ChargeTimeline(points: [], bands: [], segments: [], summary: ChargeWindowSummary())
}

/// Reconstructs 24-hour battery-percentage curves across active usage, Li-ion CC/CV charging,
/// and sleep / unused intervals.
public enum ChargeHistoryMath {
    /// Gap between live `.sample` heartbeats above which the app was not running / Mac was asleep.
    public static let sampleOfflineThreshold: TimeInterval = 300
    /// Gap between any checkpoints above which the Mac was powered off or deeply unmonitored.
    public static let hardOfflineThreshold: TimeInterval = 2 * 3600
    /// Default MacBook fast-charge Constant-Current slope (`%/min` during 0–80% CC phase).
    public static let defaultCCRatePerMin: Double = 1.35

    private struct RawSubSpan {
        var start: Date
        var end: Date
        var startPct: Double
        var endPct: Double
        var regime: ChargeRegime
        var isEstimated: Bool
        var curvePoints: [(time: Date, pct: Double, est: Bool)]
    }

    public static func buildTimeline(entries: [ChargeEntry],
                                     window: ClosedRange<Date>,
                                     liveSnapshot: Snapshot? = nil) -> ChargeTimeline {
        var merged = ChargeLog.normalized(entries)
        if let snap = liveSnapshot, let pct = snap.displayPercent, window.contains(snap.time) {
            let plugged = snap.charger.connected || snap.flow.state == .charging
                || snap.flow.state == .acIdle || snap.flow.state == .batteryAssist
            let chg = snap.flow.state == .charging || snap.battery?.isCharging == true
            let liveEntry = ChargeEntry(time: snap.time, percent: pct,
                                        truePercent: snap.live?.stateOfChargePercent,
                                        pluggedIn: plugged, charging: chg, event: .sample)
            if let last = merged.last, abs(liveEntry.time.timeIntervalSince(last.time)) < 2 {
                merged[merged.count - 1] = liveEntry
            } else if merged.last.map({ liveEntry.time > $0.time }) ?? true {
                merged.append(liveEntry)
            }
        }

        // Keep at most one anchor before `window.lowerBound` and filter out anything past `window.upperBound`.
        let upToEnd = merged.filter { $0.time <= window.upperBound.addingTimeInterval(1) }
        guard !upToEnd.isEmpty else { return .empty }

        let relevant: [ChargeEntry]
        if let firstIn = upToEnd.firstIndex(where: { $0.time >= window.lowerBound }) {
            let startIdx = max(0, firstIn - 1)
            relevant = Array(upToEnd[startIdx...])
        } else {
            return .empty
        }
        guard relevant.count >= 2 else {
            if let only = relevant.first, window.contains(only.time) {
                var sum = ChargeWindowSummary()
                sum.minPercent = only.percent
                sum.maxPercent = only.percent
                sum.netDeltaPercent = 0
                let regime: ChargeRegime = only.charging ? .activeCharging : (only.pluggedIn ? .activePluggedIdle : .activeBattery)
                let pt = ChargeCurvePoint(id: 0, time: only.time, percent: Double(only.percent),
                                          regime: regime, isEstimated: false, segmentID: 0)
                return ChargeTimeline(points: [pt], bands: [], segments: [], summary: sum)
            }
            return .empty
        }

        // Build raw sub-spans across all consecutive entry pairs, then clip to `window`.
        var rawSpans: [RawSubSpan] = []
        for i in 0..<(relevant.count - 1) {
            let p0 = relevant[i]
            let p1 = relevant[i + 1]
            let dt = p1.time.timeIntervalSince(p0.time)
            guard dt > 0 else { continue }

            let priorCCRate = estimatePriorCCRate(entries: relevant, beforeIndex: i)
            let produced = expandInterval(p0: p0, p1: p1, priorCCRatePerMin: priorCCRate)
            for span in produced {
                if let clipped = clipSpan(span, to: window) {
                    rawSpans.append(clipped)
                }
            }
        }

        guard !rawSpans.isEmpty else { return .empty }

        // Assemble contiguous segment runs and curve points.
        var curvePoints: [ChargeCurvePoint] = []
        var segmentID = 0
        var prevRegime: ChargeRegime?

        for span in rawSpans {
            if prevRegime != span.regime {
                if prevRegime != nil { segmentID += 1 }
                prevRegime = span.regime
            }
            let spanRate: Double? = {
                let d = span.end.timeIntervalSince(span.start)
                guard d >= 60 else { return nil }
                return (span.endPct - span.startPct) / (d / 3600)
            }()

            for (idx, cp) in span.curvePoints.enumerated() {
                // Avoid duplicating shared boundary timestamp within the exact same segmentID.
                if idx == 0, let last = curvePoints.last,
                   last.segmentID == segmentID, abs(last.time.timeIntervalSince(cp.time)) < 0.5 {
                    continue
                }
                curvePoints.append(ChargeCurvePoint(id: curvePoints.count, time: cp.time,
                                                    percent: cp.pct, regime: span.regime,
                                                    isEstimated: cp.est, segmentID: segmentID,
                                                    ratePerHour: spanRate))
            }
        }

        let bands = buildBands(from: rawSpans)
        let segments = buildActivitySegments(from: rawSpans)
        let summary = buildSummary(from: rawSpans, points: curvePoints)
        return ChargeTimeline(points: curvePoints, bands: bands, segments: segments, summary: summary)
    }

    // MARK: - Interval Classification & CC/CV Synthesis

    private static func expandInterval(p0: ChargeEntry, p1: ChargeEntry,
                                       priorCCRatePerMin: Double?) -> [RawSubSpan] {
        let dt = p1.time.timeIntervalSince(p0.time)
        let y0 = Double(p0.percent)
        let y1 = Double(p1.percent)
        let isInactive = classifyInactive(p0: p0, p1: p1, dt: dt)

        let bothPlugged = p0.pluggedIn && p1.pluggedIn
        let anyPlugged = p0.pluggedIn || p1.pluggedIn
        let gainedCharge = y1 - y0 >= 1.0
        let activelyCharging = (p0.charging && y1 >= y0) || (anyPlugged && gainedCharge)

        let baseRegime: ChargeRegime
        if isInactive {
            if activelyCharging {
                baseRegime = .inactiveCharging
            } else if bothPlugged {
                baseRegime = .inactivePluggedIdle
            } else {
                baseRegime = .inactiveBattery
            }
        } else {
            if activelyCharging {
                baseRegime = .activeCharging
            } else if bothPlugged {
                baseRegime = .activePluggedIdle
            } else {
                baseRegime = .activeBattery
            }
        }

        // Synthesize Li-ion CC/CV taper (+ plateau for overnight plugged-in sleep) on sparse charging spans.
        if baseRegime.isCharging && (y1 - y0) >= 4.0 && dt >= 600 {
            let rCC = priorCCRatePerMin ?? defaultCCRatePerMin
            let u0 = canonicalChargeMinutes(atPercent: y0, ccRatePerMin: rCC)
            let u1 = canonicalChargeMinutes(atPercent: y1, ccRatePerMin: rCC)
            let nominalMin = max(u1 - u0, 1.0)
            let actualMin = dt / 60.0

            // Overnight / extended sleep while plugged in: reached target level (`≥ 78%`) well before wake,
            // then held flat on AC for the remainder of the sleep window.
            if isInactive && actualMin > nominalMin * 1.25 && y1 >= 78.0 {
                let chargeDuration = nominalMin * 60.0
                let fullTime = p0.time.addingTimeInterval(chargeDuration)
                let risePoints = sampleCCCV(from: p0.time, to: fullTime, u0: u0, u1: u1,
                                            y0: y0, y1: y1, ccRatePerMin: rCC, endpointsEstimated: (false, true))
                let riseSpan = RawSubSpan(start: p0.time, end: fullTime, startPct: y0, endPct: y1,
                                          regime: .inactiveCharging, isEstimated: true, curvePoints: risePoints)
                let holdPoints = sampleLinear(from: fullTime, to: p1.time, y0: y1, y1: y1,
                                              endpointsEstimated: (true, false))
                let holdSpan = RawSubSpan(start: fullTime, end: p1.time, startPct: y1, endPct: y1,
                                          regime: .inactivePluggedIdle, isEstimated: true, curvePoints: holdPoints)
                return [riseSpan, holdSpan]
            }

            let curve = sampleCCCV(from: p0.time, to: p1.time, u0: u0, u1: u1,
                                   y0: y0, y1: y1, ccRatePerMin: rCC,
                                   endpointsEstimated: (false, false))
            return [RawSubSpan(start: p0.time, end: p1.time, startPct: y0, endPct: y1,
                               regime: baseRegime, isEstimated: isInactive || dt >= 900, curvePoints: curve)]
        }

        // Standard direct interval (active live telemetry or linear sleep/standby drift).
        let pts = sampleLinear(from: p0.time, to: p1.time, y0: y0, y1: y1,
                               endpointsEstimated: (false, false), markInteriorEstimated: isInactive)
        return [RawSubSpan(start: p0.time, end: p1.time, startPct: y0, endPct: y1,
                           regime: baseRegime, isEstimated: isInactive, curvePoints: pts)]
    }

    private static func sampleLinear(from start: Date, to end: Date, y0: Double, y1: Double,
                                     endpointsEstimated: (Bool, Bool),
                                     markInteriorEstimated: Bool = true) -> [(time: Date, pct: Double, est: Bool)] {
        let dt = end.timeIntervalSince(start)
        guard dt > 900 else {
            return [(start, y0, endpointsEstimated.0), (end, y1, endpointsEstimated.1)]
        }
        let steps = min(max(Int((dt / 900.0).rounded(.up)), 2), 64)
        return (0...steps).map { s in
            if s == 0 { return (start, y0, endpointsEstimated.0) }
            if s == steps { return (end, y1, endpointsEstimated.1) }
            let frac = Double(s) / Double(steps)
            return (start.addingTimeInterval(dt * frac), y0 + (y1 - y0) * frac, markInteriorEstimated)
        }
    }

    private static func classifyInactive(p0: ChargeEntry, p1: ChargeEntry, dt: TimeInterval) -> Bool {
        if p0.event == .sleep || p0.event == .darkWake { return true }
        if p1.event == .darkWake { return true }
        if dt > hardOfflineThreshold { return true }
        if p0.event == .sample && p1.event == .sample && dt > sampleOfflineThreshold { return true }
        return false
    }

    /// Canonical C¹-smooth Li-ion CC/CV charging curve:
    /// - `0% → 80%`: Constant Current at `ccRatePerMin` (`%/min`).
    /// - `80% → 100%`: Constant Voltage exponential taper matching slope `ccRatePerMin` at the 80% knee.
    public static func canonicalChargeMinutes(atPercent y: Double,
                                              ccRatePerMin: Double = defaultCCRatePerMin) -> Double {
        let r = min(max(ccRatePerMin, 0.3), 3.0)
        let clamped = min(max(y, 0.0), 100.0)
        let knee = 80.0
        let asym = 100.5
        if clamped <= knee {
            return clamped / r
        }
        let tau = (asym - knee) / r
        return knee / r + tau * log((asym - knee) / (asym - clamped))
    }

    /// Inverse of `canonicalChargeMinutes`: returns battery `%` at canonical charge minute `u`.
    public static func canonicalChargePercent(atMinutes u: Double,
                                              ccRatePerMin: Double = defaultCCRatePerMin) -> Double {
        let r = min(max(ccRatePerMin, 0.3), 3.0)
        if u <= 0 { return 0 }
        let knee = 80.0
        let asym = 100.5
        let uKnee = knee / r
        if u <= uKnee {
            return u * r
        }
        let tau = (asym - knee) / r
        let pct = asym - (asym - knee) * exp(-(u - uKnee) / tau)
        return min(max(pct, 0.0), 100.0)
    }

    private static func sampleCCCV(from start: Date, to end: Date,
                                   u0: Double, u1: Double, y0: Double, y1: Double,
                                   ccRatePerMin: Double,
                                   endpointsEstimated: (Bool, Bool)) -> [(time: Date, pct: Double, est: Bool)] {
        let dt = end.timeIntervalSince(start)
        let steps = min(max(Int((dt / 180.0).rounded(.up)), 2), 36)
        var out: [(time: Date, pct: Double, est: Bool)] = []
        out.reserveCapacity(steps + 1)
        for s in 0...steps {
            if s == 0 {
                out.append((start, y0, endpointsEstimated.0))
            } else if s == steps {
                out.append((end, y1, endpointsEstimated.1))
            } else {
                let frac = Double(s) / Double(steps)
                let t = start.addingTimeInterval(dt * frac)
                let u = u0 + (u1 - u0) * frac
                let pct = canonicalChargePercent(atMinutes: u, ccRatePerMin: ccRatePerMin)
                out.append((t, min(max(pct, min(y0, y1)), max(y0, y1)), true))
            }
        }
        return out
    }

    /// Infers the pre-gap CC charging rate (`%/min`) when live charging samples exist shortly before `beforeIndex`.
    private static func estimatePriorCCRate(entries: [ChargeEntry], beforeIndex idx: Int) -> Double? {
        guard idx > 0 else { return nil }
        let anchor = entries[idx]
        guard anchor.percent < 78 else { return nil }
        var earliest = idx
        for j in stride(from: idx - 1, through: 0, by: -1) {
            let e = entries[j]
            let age = anchor.time.timeIntervalSince(e.time)
            if age > 1200 { break }
            guard (e.charging || e.pluggedIn), e.percent <= anchor.percent else { break }
            earliest = j
        }
        guard earliest < idx else { return nil }
        let start = entries[earliest]
        let dMin = anchor.time.timeIntervalSince(start.time) / 60.0
        let dPct = Double(anchor.percent - start.percent)
        guard dMin >= 3.0, dPct >= 2.0 else { return nil }
        return min(max(dPct / dMin, 0.45), 2.2)
    }

    // MARK: - Clipping, Bands, & Summaries

    private static func clipSpan(_ span: RawSubSpan, to window: ClosedRange<Date>) -> RawSubSpan? {
        guard span.end > window.lowerBound && span.start < window.upperBound else { return nil }
        let lo = max(span.start, window.lowerBound)
        let hi = min(span.end, window.upperBound)
        guard hi > lo else { return nil }

        if lo == span.start && hi == span.end {
            return span
        }

        func interpolatePct(at t: Date) -> Double {
            let pts = span.curvePoints
            guard let first = pts.first, let last = pts.last else { return span.startPct }
            if t <= first.time { return first.pct }
            if t >= last.time { return last.pct }
            for k in 0..<(pts.count - 1) {
                let a = pts[k]
                let b = pts[k + 1]
                if t >= a.time && t <= b.time {
                    let segDt = b.time.timeIntervalSince(a.time)
                    guard segDt > 0 else { return a.pct }
                    let f = t.timeIntervalSince(a.time) / segDt
                    return a.pct + (b.pct - a.pct) * f
                }
            }
            return last.pct
        }

        let loPct = interpolatePct(at: lo)
        let hiPct = interpolatePct(at: hi)
        var clippedPts: [(time: Date, pct: Double, est: Bool)] = [(lo, loPct, span.isEstimated)]
        for pt in span.curvePoints where pt.time > lo && pt.time < hi {
            clippedPts.append(pt)
        }
        clippedPts.append((hi, hiPct, span.isEstimated))

        return RawSubSpan(start: lo, end: hi, startPct: loPct, endPct: hiPct,
                          regime: span.regime, isEstimated: span.isEstimated, curvePoints: clippedPts)
    }

    private static func buildBands(from spans: [RawSubSpan]) -> [ChargeSpanBand] {
        var bands: [ChargeSpanBand] = []
        func appendOrMerge(start: Date, end: Date, kind: ChargeSpanBand.Kind) {
            if let last = bands.last, last.kind == kind, abs(start.timeIntervalSince(last.end)) <= 5 {
                bands[bands.count - 1] = ChargeSpanBand(id: last.id, start: last.start, end: end, kind: kind)
            } else {
                bands.append(ChargeSpanBand(id: bands.count, start: start, end: end, kind: kind))
            }
        }
        for s in spans {
            if s.regime.isCharging {
                appendOrMerge(start: s.start, end: s.end, kind: .charging)
            } else if s.regime.isInactive {
                appendOrMerge(start: s.start, end: s.end, kind: .inactive)
            }
        }
        return bands
    }

    private static func buildActivitySegments(from spans: [RawSubSpan]) -> [ChargeActivitySegment] {
        var merged: [ChargeActivitySegment] = []
        for s in spans {
            if let last = merged.last, last.regime == s.regime, abs(s.start.timeIntervalSince(last.end)) <= 5 {
                merged[merged.count - 1] = ChargeActivitySegment(
                    id: last.id, start: last.start, end: s.end, regime: last.regime,
                    startPercent: last.startPercent, endPercent: s.endPct,
                    containsEstimatedCurve: last.containsEstimatedCurve || s.isEstimated
                )
            } else {
                merged.append(ChargeActivitySegment(
                    id: merged.count, start: s.start, end: s.end, regime: s.regime,
                    startPercent: s.startPct, endPercent: s.endPct,
                    containsEstimatedCurve: s.isEstimated
                ))
            }
        }
        // Filter out sub-minute boundary micro-slices unless it's the only segment,
        // then re-coalesce adjacent segments sharing the same regime across dropped micro-transients.
        if merged.count > 1 {
            let filtered = merged.filter { $0.duration >= 60 || abs($0.deltaPercent) >= 1 }
            if !filtered.isEmpty {
                var coalesced: [ChargeActivitySegment] = []
                for seg in filtered {
                    if let last = coalesced.last,
                       last.regime == seg.regime,
                       abs(seg.start.timeIntervalSince(last.end)) <= 65 {
                        coalesced[coalesced.count - 1] = ChargeActivitySegment(
                            id: last.id,
                            start: last.start,
                            end: seg.end,
                            regime: last.regime,
                            startPercent: last.startPercent,
                            endPercent: seg.endPercent,
                            containsEstimatedCurve: last.containsEstimatedCurve || seg.containsEstimatedCurve
                        )
                    } else {
                        coalesced.append(ChargeActivitySegment(
                            id: coalesced.count,
                            start: seg.start,
                            end: seg.end,
                            regime: seg.regime,
                            startPercent: seg.startPercent,
                            endPercent: seg.endPercent,
                            containsEstimatedCurve: seg.containsEstimatedCurve
                        ))
                    }
                }
                return coalesced
            }
        }
        return merged
    }

    private static func buildSummary(from spans: [RawSubSpan], points: [ChargeCurvePoint]) -> ChargeWindowSummary {
        var sum = ChargeWindowSummary()
        let pcts = points.map { Int($0.percent.rounded()) }
        sum.minPercent = pcts.min()
        sum.maxPercent = pcts.max()
        if let first = points.first, let last = points.last {
            sum.netDeltaPercent = Int(last.percent.rounded()) - Int(first.percent.rounded())
        }

        var activeBatDrop = 0.0
        var inactiveBatDrop = 0.0
        for s in spans {
            let dur = s.end.timeIntervalSince(s.start)
            switch s.regime {
            case .activeBattery:
                sum.activeBatteryDuration += dur
                activeBatDrop += (s.endPct - s.startPct)
            case .inactiveBattery:
                sum.inactiveBatteryDuration += dur
                inactiveBatDrop += (s.endPct - s.startPct)
            case .activeCharging, .inactiveCharging:
                sum.chargingDuration += dur
            case .activePluggedIdle, .inactivePluggedIdle:
                sum.pluggedIdleDuration += dur
            }
        }
        if sum.activeBatteryDuration >= 300 {
            sum.activeDrainPerHour = activeBatDrop / (sum.activeBatteryDuration / 3600)
        }
        if sum.inactiveBatteryDuration >= 600 {
            sum.standbyDrainPerHour = inactiveBatDrop / (sum.inactiveBatteryDuration / 3600)
        }
        return sum
    }
}
