import Foundation
import Testing
@testable import BatteryCore

struct FormatTests {
    @Test func clock() {
        let cal = Calendar(identifier: .gregorian)
        let date = cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 18, minute: 5, second: 9))!
        #expect(Format.clock(date, calendar: cal) == "18:05:09")
        #expect(Format.clock(date, seconds: false, calendar: cal) == "18:05")
        #expect(Format.clock(nil) == "—")
    }

    @Test func watts() {
        #expect(Format.watts(18.44) == "18.4 W")
        #expect(Format.watts(41.2, signed: true) == "+41.2 W")
        #expect(Format.watts(-15.6, signed: true) == "\u{2212}15.6 W")
        #expect(Format.watts(-15.6) == "\u{2212}15.6 W")
        #expect(Format.watts(-0.01, signed: true) == "0.0 W")
        #expect(Format.watts(nil) == "—")
        #expect(Format.watts(.nan) == "—")
        #expect(Format.watts(7.25, decimals: 0, unit: false) == "7")
    }

    @Test func durations() {
        #expect(Format.duration(minutes: 38) == "38 min")
        #expect(Format.duration(minutes: 221) == "3 hr 41 min")
        #expect(Format.duration(minutes: 120) == "2 hr")
        #expect(Format.duration(minutes: nil) == "—")
    }

    @Test func compactUnitsAndHex() {
        #expect(Format.compactVolts(4500) == "4.5V")
        #expect(Format.compactVolts(20000) == "20V")
        #expect(Format.compactVolts(20020) == "20.02V")
        #expect(Format.compactAmps(4700) == "4.7A")
        #expect(Format.compactAmps(1250) == "1.25A")
        #expect(Format.hex(4_194_433) == "0x00400081")
        #expect(Format.hex16(0x05AC) == "0x05AC")
    }

    @Test func misc() {
        #expect(Format.celsius(30.2) == "30.2°C")
        #expect(Format.percent(87) == "87%")
        #expect(Format.percent(82.716) == "83%")
        #expect(Format.mAh(5025) == "5025 mAh")
        #expect(Format.amps(-1.123, signed: true) == "\u{2212}1.12 A")
        #expect(Format.conditionText("Good") == "Normal")
        #expect(Format.conditionText("Service Recommended") == "Service Recommended")
        #expect(Format.conditionText("Weird") == "Weird")
        #expect(Format.stateText(.batteryAssist) == "Weak Charger · Battery Assist")
        #expect(Format.bool(true) == "Yes")
        #expect(Format.bool(false) == "No")
        #expect(Format.bool(nil) == "—")
    }
}

struct RingBufferTests {
    @Test func wrapsAndKeepsOrder() {
        var r = RingBuffer<Int>(capacity: 3)
        #expect(r.isEmpty)
        #expect(r.last == nil)
        for i in 1...5 { r.append(i) }
        #expect(r.count == 3)
        #expect(r.elements == [3, 4, 5])
        #expect(r.last == 5)
        #expect(r.suffix(2) == [4, 5])
        #expect(r.suffix(10) == [3, 4, 5])
        r.removeAll()
        #expect(r.isEmpty)
        r.append(9)
        #expect(r.elements == [9])
    }
}

struct HealthLogTests {
    private func tempLog() -> HealthLog {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("healthlog-\(UUID().uuidString)")
        return HealthLog(url: dir.appendingPathComponent("health-log.jsonl"))
    }

    private func record(_ date: String, fcc: Int = 5025, apple: Int? = nil) -> HealthRecord {
        HealthRecord(date: date, cycleCount: 283, designMAh: 6075, fullChargeMAh: fcc, nominalMAh: 5175,
                     appleMaxCapacityPercent: apple)
    }

    @Test func oneRecordPerDay() throws {
        let log = tempLog()
        defer { try? FileManager.default.removeItem(at: log.url.deletingLastPathComponent()) }
        #expect(log.load().isEmpty)
        #expect(try log.record(record("2026-12-01")))
        #expect(try !log.record(record("2026-12-01")))  // identical: no write
        #expect(try log.record(record("2026-12-01", apple: 87)))  // completes today's record
        #expect(log.load() == [record("2026-12-01", apple: 87)])
        #expect(try !log.record(record("2026-12-01")))  // a later nil never erases a known value
        #expect(try log.record(record("2026-12-02", fcc: 5020)))
        #expect(log.load().map(\.date) == ["2026-12-01", "2026-12-02"])
    }

    @Test func skipsCorruptLines() throws {
        let log = tempLog()
        defer { try? FileManager.default.removeItem(at: log.url.deletingLastPathComponent()) }
        try log.record(record("2026-12-01"))
        let handle = try FileHandle(forWritingTo: log.url)
        handle.seekToEndOfFile()
        handle.write(Data("not json\n".utf8))
        try handle.close()
        #expect(log.load().count == 1)
    }

    @Test func dayStringAndHealth() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let date = Date(timeIntervalSince1970: 1_796_254_583)  // 2026-12-02 23:36 UTC
        #expect(HealthRecord.dayString(date, calendar: cal) == "2026-12-02")
        #expect(abs((record("x").measuredHealthPercent ?? 0) - 82.716) < 0.001)
    }
}

struct SingleInstanceLockTests {
    @Test func exclusiveLockBlocksSecondAcquisitionAndReleasesCleanly() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lock-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("instance.lock")

        let first: SingleInstanceLock
        switch SingleInstanceLock.tryAcquire(at: url) {
        case let .acquired(lock): first = lock
        default:
            Issue.record("Expected first lock acquisition to succeed")
            return
        }

        switch SingleInstanceLock.tryAcquire(at: url) {
        case let .alreadyRunning(holderPID):
            #expect(holderPID == getpid())
        default:
            Issue.record("Expected second lock acquisition to report alreadyRunning")
        }

        first.release()

        switch SingleInstanceLock.tryAcquire(at: url) {
        case let .acquired(reacquired):
            reacquired.release()
        default:
            Issue.record("Expected lock re-acquisition to succeed after release")
        }
    }
}
