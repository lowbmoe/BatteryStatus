import Foundation

/// Text pieces shared by the menu bar app and the CLI.
extension Snapshot {
    /// "~38 min to full", "~3 hr 12 min remaining", "Calculating…", or nil when not applicable.
    public var timeEstimateText: String? {
        switch flow.state {
        case .charging:
            guard let m = systemTimeEstimateMin else { return "Calculating…" }
            return "~\(Format.duration(minutes: m)) to full"
        case .onBattery, .batteryAssist:
            guard let m = systemTimeEstimateMin else { return "Calculating…" }
            return "~\(Format.duration(minutes: m)) remaining"
        case .acIdle:
            return battery?.fullyCharged == true ? "Fully Charged" : nil
        case .unknown:
            return nil
        }
    }

    /// Percentage macOS shows, falling back to IOPS and then the true charge level.
    public var displayPercent: Int? {
        battery?.displayPercent ?? powerSource?.currentCapacity ?? live?.stateOfChargePercent.map { Int($0.rounded()) }
    }
}

extension ChargerInfo {
    /// "96W USB-C Power Adapter", else manufacturer / vendor, else "USB-C PD Charger".
    public var titleText: String {
        if let name { return name }
        if let m = manufacturer ?? vendorName { return "\(m) Charger" }
        if !profiles.isEmpty { return "USB-C PD Charger" }
        if let familyName { return familyName }
        return "External Power"
    }

    /// Friendly port label, e.g. `"USB-C #3"` (from `IOPort`) or `"Port #2"` (controller index).
    public var portDisplayText: String? {
        if let portName { return portName }
        if let portIndex { return "Port #\(portIndex)" }
        return nil
    }

    /// Negotiated voltage × current, e.g. "20V × 3.5A (max 4.7A)".
    public var contractText: String? {
        if let c = contract, let mv = c.voltageMV, let ma = c.operatingCurrentMA {
            var s = "\(Format.compactVolts(mv)) × \(Format.compactAmps(ma))"
            if let mx = c.maxCurrentMA, mx != ma { s += " (max \(Format.compactAmps(mx)))" }
            return s
        }
        if let mv = voltageMV, let ma = currentMA {
            return "\(Format.compactVolts(mv)) × \(Format.compactAmps(ma))"
        }
        return nil
    }

    /// Compact negotiated voltage × current without the `(max ...)` suffix for tight spaces.
    public var compactContractText: String? {
        if let c = contract, let mv = c.voltageMV, let ma = c.operatingCurrentMA {
            return "\(Format.compactVolts(mv)) × \(Format.compactAmps(ma))"
        }
        if let mv = voltageMV, let ma = currentMA {
            return "\(Format.compactVolts(mv)) × \(Format.compactAmps(ma))"
        }
        return nil
    }

    /// "5V 3A | 9V 3A | [20V 5A] | PPS 4.5–21V 5A" with the active profile in brackets.
    public var profilesText: String? {
        guard !profiles.isEmpty else { return nil }
        return profiles.enumerated().map { i, p in
            i == activeProfileIndex ? "[\(p.summary)]" : p.summary
        }.joined(separator: " | ")
    }
}
