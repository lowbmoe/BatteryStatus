#if DEBUG
import BatteryCore
import Foundation

/// Developer aid, debug builds only: `BatteryStatus --trace-state` prints a timestamped
/// line whenever the displayed power state or charger connection changes, to measure how
/// quickly the app follows a plug / unplug.
@MainActor
enum StateTracer {
    static func startIfRequested(monitor: PowerMonitor) {
        guard CommandLine.arguments.contains("--trace-state") else { return }
        Task { @MainActor in
            var last = ""
            while !Task.isCancelled {
                let s = monitor.display
                let key = "\(Format.stateText(s.flow.state)) connected=\(s.charger.connected)"
                if key != last {
                    let ms = Int(Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1) * 1000)
                    print(String(format: "%@.%03d %@ adapter=%@ battery=%@ charger=%@", Format.clock(Date()), ms, key,
                                 Format.watts(s.flow.adapterW), Format.watts(s.flow.batteryW, signed: true),
                                 s.charger.titleText))
                    fflush(stdout)
                    last = key
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
}
#endif
