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

/// Reads physical USB-C / MagSafe `IOPort` nodes and their USB-PD `CC` / `SOP` / `SOP'` children from the IORegistry.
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

            for child in children(of: service) {
                defer { IOObjectRelease(child) }
                let cls = className(of: child)
                if cls == "IOPortFeaturePowerIn" {
                    powerInProps = properties(of: child)
                } else if cls == "IOPortTransportStateCC" {
                    ccProps = properties(of: child)
                    for grand in children(of: child) {
                        defer { IOObjectRelease(grand) }
                        let gCls = className(of: grand)
                        guard let gProps = properties(of: grand) else { continue }
                        let addr = PV.string(gProps["AddressDescription"]) ?? PV.string(gProps["Address Description"]) ?? ""
                        if gCls == "IOPortTransportComponentCCUSBPDSOPp" || addr == "SOP'" || addr == "SOPp" || gCls.contains("SOPPrime") {
                            sopPrimeProps = gProps
                        } else if gCls == "IOPortTransportComponentCCUSBPDSOP" || addr == "SOP" {
                            sopProps = gProps
                        }
                    }
                }
            }

            guard let parsed = IOPortParser.parse(portProps: portProps, parentRID: parentRID,
                                                  powerInProps: powerInProps, ccProps: ccProps,
                                                  sopProps: sopProps, sopPrimeProps: sopPrimeProps) else {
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
                if let pt = sopP.productTypeDescription { raw.append(RawEntry(key: "\(prefix).SOPp.ProductType", value: pt)) }
                if let cable = sopP.cableVDO {
                    raw.append(RawEntry(key: "\(prefix).SOPp.Cable", value: cable.summary))
                }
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
