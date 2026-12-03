import Foundation

/// One daily battery-health record.
public struct HealthRecord: Sendable, Codable, Equatable {
    /// Local calendar day, "yyyy-MM-dd".
    public var date: String
    public var cycleCount: Int?
    public var designMAh: Int?
    public var fullChargeMAh: Int?
    public var nominalMAh: Int?
    public var appleMaxCapacityPercent: Int?

    public init(date: String, cycleCount: Int?, designMAh: Int?, fullChargeMAh: Int?,
                nominalMAh: Int?, appleMaxCapacityPercent: Int?) {
        self.date = date
        self.cycleCount = cycleCount
        self.designMAh = designMAh
        self.fullChargeMAh = fullChargeMAh
        self.nominalMAh = nominalMAh
        self.appleMaxCapacityPercent = appleMaxCapacityPercent
    }

    public init(date: String, battery: BatteryInfo, apple: AppleReport?) {
        self.init(date: date, cycleCount: battery.cycleCount, designMAh: battery.designMAh,
                  fullChargeMAh: battery.fullChargeMAh, nominalMAh: battery.nominalMAh,
                  appleMaxCapacityPercent: apple?.maxCapacityPercent)
    }

    public var measuredHealthPercent: Double? {
        guard let f = fullChargeMAh, let d = designMAh, d > 0 else { return nil }
        return Double(f) * 100 / Double(d)
    }

    public static func dayString(_ date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// Append-only JSON-lines file with at most one record per day.
public struct HealthLog: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("BatteryStatus/health-log.jsonl")
    }

    /// Records in file order; unreadable lines are skipped.
    public func load() -> [HealthRecord] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        return text.split(separator: "\n").compactMap { line in
            try? decoder.decode(HealthRecord.self, from: Data(line.utf8))
        }
    }

    /// Stores `record` unless today's record already says the same thing.
    /// A record for the same day replaces the earlier one (so a late system_profiler
    /// result can complete it). Returns true when the file changed.
    @discardableResult
    public func record(_ record: HealthRecord) throws -> Bool {
        var records = load()
        if let last = records.last, last.date == record.date {
            guard last != record else { return false }
            records[records.count - 1] = merged(old: last, new: record)
            if records.last == last { return false }
        } else {
            records.append(record)
        }
        try write(records)
        return true
    }

    private func merged(old: HealthRecord, new: HealthRecord) -> HealthRecord {
        var r = new
        r.appleMaxCapacityPercent = new.appleMaxCapacityPercent ?? old.appleMaxCapacityPercent
        r.cycleCount = new.cycleCount ?? old.cycleCount
        r.designMAh = new.designMAh ?? old.designMAh
        r.fullChargeMAh = new.fullChargeMAh ?? old.fullChargeMAh
        r.nominalMAh = new.nominalMAh ?? old.nominalMAh
        return r
    }

    private func write(_ records: [HealthRecord]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let lines = try records.map { String(decoding: try encoder.encode($0), as: UTF8.self) }
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}
