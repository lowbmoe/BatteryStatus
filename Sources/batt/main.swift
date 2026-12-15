import BatteryCore
import Foundation

// batt — print battery, charger, and power status.

struct Options {
    var watch = false
    var json = false
    var raw = false
    var profiler = true
    var interval: Double = 1

    static let usage = """
    Usage: batt [options]
      (no options)   Print a one-shot summary
      --watch, -w    Print live power lines on an interval (Ctrl-C to stop)
      -i <sec>       Refresh interval for --watch in seconds (default: 1)
      --json         Output one full snapshot as JSON
      --raw          Print all raw key-value pairs (SMC / IOPS / AppleSmartBattery)
      --fast         Skip system_profiler (~1s faster, omits Apple health)
      --help, -h     Show this help
    """

    static func parse(_ args: [String]) -> Options {
        var o = Options()
        var i = 0
        while i < args.count {
            switch args[i] {
            case "--watch", "-w": o.watch = true
            case "--json": o.json = true
            case "--raw": o.raw = true
            case "--fast": o.profiler = false
            case "-i":
                i += 1
                guard i < args.count, let v = Double(args[i]), v >= 0.2 else { fail("-i requires a number of seconds >= 0.2") }
                o.interval = v
            case "--help", "-h":
                print(usage)
                exit(0)
            default:
                fail("unknown option: \(args[i])")
            }
            i += 1
        }
        return o
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("batt: \(message)\n\n\(usage)\n".utf8))
        exit(2)
    }
}

let options = Options.parse(Array(CommandLine.arguments.dropFirst()))
let sampler = LiveSampler()

@MainActor
func readSnapshot(apple: AppleReport?) -> Snapshot {
    let registry = BatteryRegistryReader.read()
    let ioPorts = IOPortReader.read().ports
    let portOptions = ChargerResolver.activePort(registry?.info.ports ?? []).flatMap {
        sampler.portOptions(forPortIndex: $0.index)
    }
    let portCount = max(registry?.info.ports.count ?? 0, ioPorts.count, 4)
    let livePowerOut = sampler.livePowerOut(portCount: portCount)
    return Snapshot.build(smcSample: sampler.sample(),
                          battery: registry?.info,
                          powerSource: PowerSourcesReader.read().state,
                          iopsAdapter: PowerSourcesReader.adapterDetails().details,
                          apple: apple,
                          ioPorts: ioPorts,
                          portOptions: portOptions,
                          livePowerOut: livePowerOut)
}

if options.raw {
    func section(_ title: String, _ kind: RawDataSection, _ entries: [RawEntry]) {
        print("== \(title) ==")
        if entries.isEmpty { print("(none)") }
        for e in entries {
            if let desc = e.descriptionText(in: kind) {
                print("\(e.key) = \(e.value)  # \(desc)")
            } else {
                print("\(e.key) = \(e.value)")
            }
        }
        print()
    }
    section("SMC", .smc, sampler.rawEntries())
    section("IOPS Battery", .iopsBattery, PowerSourcesReader.read().raw)
    section("IOPS Charger", .iopsCharger, PowerSourcesReader.adapterDetails().raw)
    section("IOPort", .ioPort, IOPortReader.read().raw)
    section("AppleSmartBattery", .registry, BatteryRegistryReader.read()?.raw ?? [])
    if options.profiler, let data = await SystemProfilerReader.fetchData() {
        print("== system_profiler SPPowerDataType ==")
        print(String(decoding: data, as: UTF8.self))
    }
    exit(0)
}

let apple = options.profiler ? await SystemProfilerReader.fetch() : nil

if options.json {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    let data = try encoder.encode(readSnapshot(apple: apple))
    print(String(decoding: data, as: UTF8.self))
    exit(0)
}

if options.watch {
    print(Report.watchHeader)
    while true {
        print(Report.watchLine(readSnapshot(apple: apple)))
        fflush(stdout)
        try await Task.sleep(for: .seconds(options.interval))
    }
}

print(Report.summary(readSnapshot(apple: apple), profilerRequested: options.profiler))
