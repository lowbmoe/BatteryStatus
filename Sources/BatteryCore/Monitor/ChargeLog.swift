import Foundation

/// Lifecycle / source classification of a battery-percentage observation.
public enum ChargePointEvent: String, Codable, Sendable, Equatable {
    /// Live sample recorded while BatteryStatus is running.
    case sample
    /// Captured immediately before the Mac enters sleep (`willSleep` or `powerd` Sleep).
    case sleep
    /// Brief maintenance wake while asleep (`powerd` DarkWake).
    case darkWake
    /// Captured upon waking from sleep (`didWake` or `powerd` Wake).
    case wake
    /// Active checkpoint backfilled from macOS power management logs.
    case system
}

/// One persisted battery-percentage observation.
public struct ChargeEntry: Codable, Sendable, Equatable {
    public var time: Date
    /// Displayed macOS battery percentage (0...100).
    public var percent: Int
    /// Physical SoC (remaining ÷ fullCharge) when known.
    public var truePercent: Double?
    /// External AC power connected.
    public var pluggedIn: Bool
    /// Battery actively receiving charge.
    public var charging: Bool
    public var event: ChargePointEvent

    public init(time: Date, percent: Int, truePercent: Double? = nil,
                pluggedIn: Bool, charging: Bool, event: ChargePointEvent = .sample) {
        self.time = Date(timeIntervalSince1970: time.timeIntervalSince1970.rounded())
        self.percent = min(max(percent, 0), 100)
        self.truePercent = truePercent.map { ($0 * 10).rounded() / 10 }
        self.pluggedIn = pluggedIn
        self.charging = charging
        self.event = event
    }

    private enum CodingKeys: String, CodingKey {
        case timestamp = "t"
        case percent = "pct"
        case truePercent = "truePct"
        case pluggedIn = "ac"
        case charging = "chg"
        case event = "ev"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let ts = try c.decode(TimeInterval.self, forKey: .timestamp)
        let pct = try c.decode(Int.self, forKey: .percent)
        let truePct = try c.decodeIfPresent(Double.self, forKey: .truePercent)
        let ac = try c.decode(Bool.self, forKey: .pluggedIn)
        let chg = try c.decode(Bool.self, forKey: .charging)
        let ev = try c.decodeIfPresent(ChargePointEvent.self, forKey: .event) ?? .sample
        self.init(time: Date(timeIntervalSince1970: ts), percent: pct, truePercent: truePct,
                  pluggedIn: ac, charging: chg, event: ev)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Int64(time.timeIntervalSince1970.rounded()), forKey: .timestamp)
        try c.encode(percent, forKey: .percent)
        try c.encodeIfPresent(truePercent, forKey: .truePercent)
        try c.encode(pluggedIn, forKey: .pluggedIn)
        try c.encode(charging, forKey: .charging)
        if event != .sample {
            try c.encode(event, forKey: .event)
        }
    }
}

/// Persistent JSON-lines store for rolling battery-percentage history (retains 7 days by default).
public struct ChargeLog: Sendable {
    public static let defaultRetention: TimeInterval = 7 * 86_400

    public let url: URL
    public let retention: TimeInterval

    public init(url: URL = ChargeLog.defaultURL, retention: TimeInterval = ChargeLog.defaultRetention) {
        self.url = url
        self.retention = retention
    }

    public static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("BatteryStatus/charge-log.jsonl")
    }

    /// Loads stored entries newer than `now - retention`, sorted oldest-first; corrupt lines are skipped.
    public func load(now: Date = Date()) -> [ChargeEntry] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        let cutoff = now.addingTimeInterval(-retention)
        let decoder = JSONDecoder()
        let parsed = text.split(separator: "\n").compactMap { line -> ChargeEntry? in
            guard let entry = try? decoder.decode(ChargeEntry.self, from: Data(line.utf8)),
                  entry.time >= cutoff else { return nil }
            return entry
        }
        return Self.normalized(parsed)
    }

    /// Appends one entry in O(1) to the JSONL file.
    public func append(_ entry: ChargeEntry) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var data = try encoder.encode(entry)
        data.append(0x0A)
        if FileManager.default.fileExists(atPath: url.path) {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } else {
            try data.write(to: url, options: .atomic)
        }
    }

    /// Atomically rewrites `entries` keeping only records within `retention` of `now`.
    public func compact(_ entries: [ChargeEntry], now: Date = Date()) throws -> [ChargeEntry] {
        let cutoff = now.addingTimeInterval(-retention)
        let kept = Self.normalized(entries.filter { $0.time >= cutoff })
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let body = try kept.map { String(decoding: try encoder.encode($0), as: UTF8.self) }.joined(separator: "\n")
        let content = body.isEmpty ? "" : body + "\n"
        try content.write(to: url, atomically: true, encoding: .utf8)
        return kept
    }

    /// Sampling cadence policy:
    /// - Lifecycle transitions (`.sleep`, `.wake`, `.darkWake`) are always recorded.
    /// - State flips (`pluggedIn` or `charging`) are recorded immediately.
    /// - Integer `%` steps are recorded when at least 10 s apart.
    /// - Otherwise a 60 s heartbeat proves the Mac remained awake and monitored.
    public static func shouldRecord(new: ChargeEntry, last: ChargeEntry?,
                                    heartbeatInterval: TimeInterval = 60) -> Bool {
        guard let last else { return true }
        if new.event == .sleep || new.event == .wake || new.event == .darkWake { return true }
        let dt = new.time.timeIntervalSince(last.time)
        if dt < 0 { return false }
        if new.pluggedIn != last.pluggedIn || new.charging != last.charging {
            return dt >= 1 || new.percent != last.percent
        }
        if new.percent != last.percent && dt >= 10 {
            return true
        }
        return dt >= heartbeatInterval
    }

    /// Merges high-frequency local `ChargeLog` entries with macOS `powerd` ASL backfill:
    /// - Keeps all local entries.
    /// - Inserts `system` sleep/darkWake/wake markers when no local lifecycle marker sits within ±30 s.
    /// - Inserts `system` active checkpoints only inside gaps (> 90 s from any local entry).
    public static func merge(local: [ChargeEntry], system: [ChargeEntry]) -> [ChargeEntry] {
        guard !system.isEmpty else { return normalized(local) }
        let sortedLocal = normalized(local)
        guard !sortedLocal.isEmpty else { return normalized(system) }

        let localTimes = sortedLocal.map { $0.time.timeIntervalSince1970 }
        let localLifecycleTimes = sortedLocal
            .filter { $0.event == .sleep || $0.event == .wake }
            .map { $0.time.timeIntervalSince1970 }

        func hasNear(_ ts: TimeInterval, in sorted: [TimeInterval], tolerance: TimeInterval) -> Bool {
            var lo = 0
            var hi = sorted.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if sorted[mid] < ts { lo = mid + 1 } else { hi = mid }
            }
            if lo < sorted.count && abs(sorted[lo] - ts) <= tolerance { return true }
            if lo > 0 && abs(sorted[lo - 1] - ts) <= tolerance { return true }
            return false
        }

        var combined = sortedLocal
        for entry in system {
            let ts = entry.time.timeIntervalSince1970
            switch entry.event {
            case .sleep, .wake:
                if !hasNear(ts, in: localLifecycleTimes, tolerance: 30) {
                    combined.append(entry)
                }
            case .darkWake:
                if !hasNear(ts, in: localTimes, tolerance: 45) {
                    combined.append(entry)
                }
            case .system, .sample:
                if !hasNear(ts, in: localTimes, tolerance: 90) {
                    combined.append(entry)
                }
            }
        }
        return normalized(combined)
    }

    public static func normalized(_ entries: [ChargeEntry]) -> [ChargeEntry] {
        guard entries.count > 1 else { return entries }
        let sorted = entries.sorted {
            if $0.time != $1.time { return $0.time < $1.time }
            return priority($0.event) < priority($1.event)
        }
        var out: [ChargeEntry] = []
        out.reserveCapacity(sorted.count)
        for e in sorted {
            if let last = out.last, last.time == e.time {
                // Prefer explicit lifecycle events or local samples over generic system summaries at identical second.
                if priority(e.event) > priority(last.event) {
                    out[out.count - 1] = e
                }
            } else {
                out.append(e)
            }
        }
        return out
    }

    private static func priority(_ event: ChargePointEvent) -> Int {
        switch event {
        case .system: return 0
        case .darkWake: return 1
        case .sample: return 2
        case .sleep, .wake: return 3
        }
    }
}
