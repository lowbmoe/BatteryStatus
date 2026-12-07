import Foundation
import IOKit
import IOKit.ps
import notify

/// Reads the `AppleSmartBattery` IORegistry entry.
public enum BatteryRegistryReader {
    /// The raw property dictionary, or nil when the machine has no battery service.
    public static func readProperties() -> [String: Any]? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else { return nil }
        return dict
    }

    public static func read() -> (info: BatteryInfo, raw: [RawEntry])? {
        guard let props = readProperties() else { return nil }
        return (BatteryRegistryParser.parse(props), BatteryRegistryParser.rawEntries(props))
    }
}

/// Reads physical USB-C / MagSafe `IOPort` nodes and their USB-PD `CC` / `SOP` / `SOP'` / `SOP''` / USB children from the IORegistry.
public enum IOPortReader {
    public static func read() -> (ports: [PhysicalPortInfo], raw: [RawEntry]) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOPort"), &iterator) == KERN_SUCCESS else {
            return ([], [])
        }
        defer { IOObjectRelease(iterator) }

        var ports: [PhysicalPortInfo] = []
        var raw: [RawEntry] = []

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let portProps = properties(of: service) else { continue }

            var parentRID: Int?
            var parent: io_registry_entry_t = 0
            if IORegistryEntryGetParentEntry(service, kIOServicePlane, &parent) == KERN_SUCCESS {
                defer { IOObjectRelease(parent) }
                if let pProps = properties(of: parent) {
                    parentRID = PV.int(pProps["RID"])
                }
            }

            var powerInProps: [String: Any]?
            var ccProps: [String: Any]?
            var sopProps: [String: Any]?
            var sopPrimeProps: [String: Any]?
            var sopDoublePrimeProps: [String: Any]?
            var usb2Props: [String: Any]?
            var usb3Props: [String: Any]?

            for child in children(of: service) {
                defer { IOObjectRelease(child) }
                let cls = className(of: child)
                if cls == "IOPortFeaturePowerIn" {
                    powerInProps = properties(of: child)
                } else if cls == "IOPortTransportStateUSB3" {
                    if let p = properties(of: child), PV.bool(p["Active"]) == true { usb3Props = p }
                } else if cls == "IOPortTransportStateUSB2" {
                    if let p = properties(of: child), PV.bool(p["Active"]) == true { usb2Props = p }
                } else if cls == "IOPortTransportStateCC" {
                    ccProps = properties(of: child)
                    for grand in children(of: child) {
                        defer { IOObjectRelease(grand) }
                        let gCls = className(of: grand)
                        guard let gProps = properties(of: grand) else { continue }
                        let addr = PV.string(gProps["AddressDescription"]) ?? PV.string(gProps["Address Description"]) ?? ""
                        if gCls == "IOPortTransportComponentCCUSBPDSOPpp" || addr == "SOP''" || addr == "SOPpp" || gCls.contains("SOPDoublePrime") {
                            sopDoublePrimeProps = gProps
                        } else if gCls == "IOPortTransportComponentCCUSBPDSOPp" || addr == "SOP'" || addr == "SOPp" || gCls.contains("SOPPrime") {
                            sopPrimeProps = gProps
                        } else if gCls == "IOPortTransportComponentCCUSBPDSOP" || addr == "SOP" {
                            sopProps = gProps
                        }
                    }
                }
            }

            guard let parsed = IOPortParser.parse(portProps: portProps, parentRID: parentRID,
                                                  powerInProps: powerInProps, ccProps: ccProps,
                                                  sopProps: sopProps,
                                                  sopPrimeProps: sopPrimeProps,
                                                  sopDoublePrimeProps: sopDoublePrimeProps,
                                                  usbProps: usb3Props ?? usb2Props) else {
                continue
            }
            ports.append(parsed)

            let prefix = parsed.portDescription
            raw.append(RawEntry(key: "\(prefix).ConnectionActive", value: parsed.connectionActive ? "true" : "false"))
            if let rid = parsed.rid { raw.append(RawEntry(key: "\(prefix).HPM_RID", value: "\(rid)")) }
            if let orient = parsed.orientationText { raw.append(RawEntry(key: "\(prefix).PlugOrientation", value: orient)) }
            if let active = parsed.activeCable { raw.append(RawEntry(key: "\(prefix).ActiveCable", value: active ? "true" : "false")) }
            if let optical = parsed.opticalCable { raw.append(RawEntry(key: "\(prefix).OpticalCable", value: optical ? "true" : "false")) }
            if let fw = parsed.fwVersionHex { raw.append(RawEntry(key: "\(prefix).FWVersion", value: fw)) }
            if let sr = parsed.statusRegHex { raw.append(RawEntry(key: "\(prefix).StatusReg", value: sr)) }
            if let dsr = parsed.dataStatusRegHex { raw.append(RawEntry(key: "\(prefix).DataStatusReg", value: dsr)) }
            if let c = parsed.connectionCount { raw.append(RawEntry(key: "\(prefix).ConnectionCount", value: "\(c)")) }
            if let p = parsed.plugEventCount { raw.append(RawEntry(key: "\(prefix).PlugEventCount", value: "\(p)")) }
            if let o = parsed.overcurrentCount { raw.append(RawEntry(key: "\(prefix).OvercurrentCount", value: "\(o)")) }
            if let sop = parsed.sop {
                if let v = sop.vendorID { raw.append(RawEntry(key: "\(prefix).SOP.VendorID", value: Format.hex16(v))) }
                if let p = sop.productID { raw.append(RawEntry(key: "\(prefix).SOP.ProductID", value: Format.hex16(p))) }
                if let b = sop.bcdDevice { raw.append(RawEntry(key: "\(prefix).SOP.bcdDevice", value: Format.hex16(b))) }
                if let r = sop.specRevision { raw.append(RawEntry(key: "\(prefix).SOP.SpecRevision", value: "\(r)")) }
                if !sop.vdos.isEmpty {
                    let words = sop.vdos.map { String(format: "0x%08X", $0) }.joined(separator: ", ")
                    raw.append(RawEntry(key: "\(prefix).SOP.VDOs", value: "[\(words)]"))
                }
            }
            if let sopP = parsed.cableSOPPrime {
                if let v = sopP.vendorID { raw.append(RawEntry(key: "\(prefix).SOPp.VendorID", value: Format.hex16(v))) }
                if let p = sopP.productID { raw.append(RawEntry(key: "\(prefix).SOPp.ProductID", value: Format.hex16(p))) }
                if let b = sopP.bcdDevice { raw.append(RawEntry(key: "\(prefix).SOPp.bcdDevice", value: Format.hex16(b))) }
                if let r = sopP.specRevision { raw.append(RawEntry(key: "\(prefix).SOPp.SpecRevision", value: "\(r)")) }
                if let pt = sopP.productTypeDescription { raw.append(RawEntry(key: "\(prefix).SOPp.ProductType", value: pt)) }
                if let cable = sopP.cableVDO {
                    raw.append(RawEntry(key: "\(prefix).SOPp.Cable", value: cable.summary))
                }
                if !sopP.vdos.isEmpty {
                    let words = sopP.vdos.map { String(format: "0x%08X", $0) }.joined(separator: ", ")
                    raw.append(RawEntry(key: "\(prefix).SOPp.VDOs", value: "[\(words)]"))
                }
            }
            if let sopPP = parsed.cableSOPDoublePrime {
                if let v = sopPP.vendorID { raw.append(RawEntry(key: "\(prefix).SOPpp.VendorID", value: Format.hex16(v))) }
                if let p = sopPP.productID { raw.append(RawEntry(key: "\(prefix).SOPpp.ProductID", value: Format.hex16(p))) }
                if !sopPP.vdos.isEmpty {
                    let words = sopPP.vdos.map { String(format: "0x%08X", $0) }.joined(separator: ", ")
                    raw.append(RawEntry(key: "\(prefix).SOPpp.VDOs", value: "[\(words)]"))
                }
            }
            if let usb = parsed.usbDevice {
                if let name = usb.productName { raw.append(RawEntry(key: "\(prefix).USB.Product", value: name)) }
                if let mfg = usb.manufacturer { raw.append(RawEntry(key: "\(prefix).USB.Manufacturer", value: mfg)) }
                if let spd = usb.speedSummary { raw.append(RawEntry(key: "\(prefix).USB.Speed", value: spd)) }
            }
        }

        ports.sort { lhs, rhs in
            let lRid = lhs.rid ?? Int.max
            let rRid = rhs.rid ?? Int.max
            if lRid != rRid { return lRid < rRid }
            if lhs.portType != rhs.portType { return lhs.portType < rhs.portType }
            return lhs.portNumber < rhs.portNumber
        }
        raw.sort { $0.key < $1.key }
        return (ports, raw)
    }

    private static func properties(of entry: io_registry_entry_t) -> [String: Any]? {
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(entry, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else { return nil }
        return dict
    }

    private static func children(of entry: io_registry_entry_t) -> [io_registry_entry_t] {
        var iter: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(entry, kIOServicePlane, &iter) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iter) }
        var out: [io_registry_entry_t] = []
        while case let child = IOIteratorNext(iter), child != 0 {
            out.append(child)
        }
        return out
    }

    private static func className(of entry: io_registry_entry_t) -> String {
        var buf = [CChar](repeating: 0, count: 128)
        guard IOObjectGetClass(entry, &buf) == KERN_SUCCESS else { return "" }
        let bytes = buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

/// Reads the public IOPS power-source API.
public enum PowerSourcesReader {
    public static func read() -> (state: PowerSourceState, raw: [RawEntry]) {
        let blob = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let providing = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() as String?
        let list = IOPSCopyPowerSourcesList(blob).takeRetainedValue() as NSArray
        var battery: [String: Any]?
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, source as CFTypeRef)?
                .takeUnretainedValue() as? [String: Any] else { continue }
            if (desc["Type"] as? String) == "InternalBattery" {
                battery = desc
                break
            }
        }
        let state = PowerSourceState.parse(providingSource: providing, battery: battery)
        return (state, battery.map { PV.flatten($0) } ?? [])
    }

    /// External adapter details; nil when nothing is connected.
    public static func adapterDetails() -> (details: AdapterDetails?, raw: [RawEntry]) {
        guard let dict = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any] else {
            return (nil, [])
        }
        return (AdapterDetails.parse(dict), PV.flatten(dict))
    }
}

/// Calls back on the main queue whenever the power source changes (plug / unplug, percentage, time).
/// Uses notify(3) so no C function-pointer callback is needed.
public final class PowerSourceObserver {
    private var tokens: [Int32] = []

    public init(onChange: @escaping @MainActor @Sendable () -> Void) {
        for name in ["com.apple.system.powersources.source", "com.apple.system.powersources.attach"] {
            var token: Int32 = 0
            let status = notify_register_dispatch(name, &token, DispatchQueue.main) { _ in
                MainActor.assumeIsolated { onChange() }
            }
            if status == UInt32(NOTIFY_STATUS_OK) { tokens.append(token) }
        }
    }

    deinit {
        for token in tokens { notify_cancel(token) }
    }
}

/// Runs `/usr/sbin/system_profiler SPPowerDataType -json` off the main thread.
public enum SystemProfilerReader {
    private final class ProcessBox: @unchecked Sendable {
        let process = Process()
    }

    public static func fetchData(timeout: TimeInterval = 10) async -> Data? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let box = ProcessBox()
                let pipe = Pipe()
                box.process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
                box.process.arguments = ["SPPowerDataType", "-json"]
                box.process.standardOutput = pipe
                box.process.standardError = FileHandle.nullDevice
                do {
                    try box.process.run()
                } catch {
                    continuation.resume(returning: nil)
                    return
                }
                let killer = DispatchWorkItem { if box.process.isRunning { box.process.terminate() } }
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: killer)
                // Drain the pipe before waiting so a full pipe buffer cannot deadlock the child.
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                box.process.waitUntilExit()
                killer.cancel()
                let ok = box.process.terminationReason == .exit && box.process.terminationStatus == 0
                continuation.resume(returning: ok ? data : nil)
            }
        }
    }

    public static func fetch(timeout: TimeInterval = 10) async -> AppleReport? {
        guard let data = await fetchData(timeout: timeout) else { return nil }
        return AppleReport.parse(data)
    }
}

/// Reads macOS `powerd` ASL archives (`/var/log/powermanagement/YYYY.MM.DD.asl`) to backfill
/// 24-hour battery percentage, Clamshell/Idle Sleep, DarkWake, and AC/Battery transitions.
/// Strictly read-only and non-root; returns `[]` when unavailable or sandboxed.
public enum PowerManagementLogReader {
    private final class ProcessBox: @unchecked Sendable {
        let process = Process()
    }

    public static let defaultDirectory = URL(fileURLWithPath: "/var/log/powermanagement", isDirectory: true)

    /// Asynchronously reads recent battery-percentage checkpoints since `since` (keeping one
    /// immediately preceding anchor point when available so chart left edges stay continuous).
    public static func fetchRecent(since: Date, now: Date = Date(),
                                   directory: URL = defaultDirectory,
                                   timeoutPerFile: TimeInterval = 5) async -> [ChargeEntry] {
        let files = candidateFiles(since: since, now: now, directory: directory)
        guard !files.isEmpty else { return [] }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                var rawChunks: [String] = []
                for file in files {
                    if let chunk = runSyslog(file: file, timeout: timeoutPerFile) {
                        rawChunks.append(chunk)
                    }
                }
                let combined = rawChunks.joined(separator: "\n")
                continuation.resume(returning: parseASLOutput(combined, since: since))
            }
        }
    }

    public static func candidateFiles(since: Date, now: Date, directory: URL,
                                      calendar: Calendar = .current) -> [URL] {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy.MM.dd"

        var names: [String] = []
        var cursor = calendar.startOfDay(for: since.addingTimeInterval(-3600))
        let endDay = calendar.startOfDay(for: now.addingTimeInterval(86_400))
        while cursor <= endDay {
            let name = "\(formatter.string(from: cursor)).asl"
            if !names.contains(name) { names.append(name) }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return names
            .map { directory.appendingPathComponent($0) }
            .filter { FileManager.default.isReadableFile(atPath: $0.path) }
    }

    private static func runSyslog(file: URL, timeout: TimeInterval) -> String? {
        let box = ProcessBox()
        let pipe = Pipe()
        box.process.executableURL = URL(fileURLWithPath: "/usr/bin/syslog")
        box.process.arguments = ["-f", file.path, "-F", "raw"]
        box.process.standardOutput = pipe
        box.process.standardError = FileHandle.nullDevice
        do {
            try box.process.run()
        } catch {
            return nil
        }
        let killer = DispatchWorkItem { if box.process.isRunning { box.process.terminate() } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: killer)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        box.process.waitUntilExit()
        killer.cancel()
        guard box.process.terminationReason == .exit && box.process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Parses `syslog -F raw` output from `powerd` ASL files into ordered `ChargeEntry` records.
    public static func parseASLOutput(_ text: String, since: Date? = nil) -> [ChargeEntry] {
        var all: [ChargeEntry] = []
        var inSleepSession = false

        for lineSub in text.split(separator: "\n") {
            let line = String(lineSub)
            guard line.hasPrefix("[") else { continue }
            // Fast pre-filter: skip high-volumeVideo/Audio assertion Created/Released lines.
            guard line.contains("batterypercentage") || line.contains("Action Summary") || line.contains("domain Start]") else {
                continue
            }
            let fields = parseBracketFields(line)
            guard let timeStr = fields["Time"], let ts = TimeInterval(timeStr) else { continue }
            let date = Date(timeIntervalSince1970: ts)
            let domain = fields["com.apple.iokit.domain"] ?? ""

            switch domain {
            case "Start":
                inSleepSession = false

            case "Sleep":
                inSleepSession = true
                if let pct = fields["batterypercentage"].flatMap(Int.init), (0...100).contains(pct) {
                    let isAC = isACPowerSource(fields["powersource"])
                    all.append(ChargeEntry(time: date, percent: pct, pluggedIn: isAC,
                                           charging: isAC && pct < 100, event: .sleep))
                }

            case "DarkWake":
                inSleepSession = true
                if let pct = fields["batterypercentage"].flatMap(Int.init), (0...100).contains(pct) {
                    let isAC = isACPowerSource(fields["powersource"])
                    all.append(ChargeEntry(time: date, percent: pct, pluggedIn: isAC,
                                           charging: isAC && pct < 100, event: .darkWake))
                }

            case "Wake":
                inSleepSession = false
                if let pct = fields["batterypercentage"].flatMap(Int.init), (0...100).contains(pct) {
                    let isAC = isACPowerSource(fields["powersource"])
                    all.append(ChargeEntry(time: date, percent: pct, pluggedIn: isAC,
                                           charging: isAC && pct < 100, event: .wake))
                }

            case "Assertions":
                guard fields["Action"] == "Summary",
                      let message = fields["Message"],
                      let summary = parseSummaryCharge(message) else { continue }
                let ev: ChargePointEvent = inSleepSession ? .darkWake : .system
                all.append(ChargeEntry(time: date, percent: summary.percent, pluggedIn: summary.isAC,
                                       charging: summary.isAC && summary.percent < 100, event: ev))

            default:
                break
            }
        }

        let normalized = ChargeLog.normalized(all)
        guard let since else { return normalized }
        guard let firstIdx = normalized.firstIndex(where: { $0.time >= since }) else {
            return normalized.last.map { [$0] } ?? []
        }
        // Keep one anchor entry immediately preceding `since` so window left edges interpolate cleanly.
        let startIdx = max(0, firstIdx - 1)
        return Array(normalized[startIdx...])
    }

    /// Bracket-depth-aware parser for `[key value]` pairs in `syslog -F raw` lines
    /// (handles nested brackets inside `[Message Summary- [System: ...] Using Batt(Charge: 92)]`).
    static func parseBracketFields(_ line: String) -> [String: String] {
        var out: [String: String] = [:]
        var depth = 0
        var tokenStart: String.Index?
        var idx = line.startIndex
        while idx < line.endIndex {
            let ch = line[idx]
            if ch == "[" {
                if depth == 0 {
                    tokenStart = line.index(after: idx)
                }
                depth += 1
            } else if ch == "]" && depth > 0 {
                depth -= 1
                if depth == 0, let start = tokenStart {
                    let content = line[start..<idx]
                    if let space = content.firstIndex(of: " ") {
                        let key = String(content[..<space])
                        let val = String(content[content.index(after: space)...])
                        out[key] = val
                    }
                    tokenStart = nil
                }
            }
            idx = line.index(after: idx)
        }
        return out
    }

    /// Extracts `(isAC, percent)` from `Summary- [...] Using AC(Charge: 81)` or `Using Batt (Charge:92%)`.
    /// Strictly requires the closing `)` so `powerd` lines truncated mid-number (`Charge: 9`) are rejected.
    static func parseSummaryCharge(_ message: String) -> (isAC: Bool, percent: Int)? {
        guard let usingRange = message.range(of: "Using ", options: [.backwards]) else { return nil }
        let tail = message[usingRange.upperBound...]
        let isAC: Bool
        if tail.hasPrefix("AC") {
            isAC = true
        } else if tail.hasPrefix("Batt") || tail.hasPrefix("BATT") {
            isAC = false
        } else {
            return nil
        }
        guard let chargeRange = tail.range(of: "Charge:"),
              let closeParen = tail[chargeRange.upperBound...].firstIndex(of: ")") else {
            return nil
        }
        var numSlice = tail[chargeRange.upperBound..<closeParen]
            .trimmingCharacters(in: .whitespaces)
        if numSlice.hasSuffix("%") { numSlice.removeLast() }
        guard let pct = Int(numSlice), (0...100).contains(pct) else { return nil }
        return (isAC, pct)
    }

    private static func isACPowerSource(_ raw: String?) -> Bool {
        guard let raw else { return false }
        return raw.uppercased().contains("AC")
    }
}
