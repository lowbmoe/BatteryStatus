import CoreFoundation
import Foundation

/// One flattened key/value pair, used by the raw-data view and `batt --raw`.
public struct RawEntry: Sendable, Hashable, Codable {
    public var key: String
    public var value: String

    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}

/// Tolerant accessors for property-list values coming from IOKit, IOPS or test fixtures.
enum PV {
    static func int(_ value: Any?) -> Int? {
        switch value {
        case let n as NSNumber: return n.intValue
        case let s as String: return Int(s.trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }

    static func double(_ value: Any?) -> Double? {
        switch value {
        case let n as NSNumber: return n.doubleValue
        case let s as String: return Double(s.trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }

    static func bool(_ value: Any?) -> Bool? {
        switch value {
        case let n as NSNumber: return n.intValue != 0
        case let s as String:
            switch s.lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        default: return nil
        }
    }

    static func string(_ value: Any?) -> String? {
        guard let s = value as? String else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    static func dict(_ value: Any?) -> [String: Any]? { value as? [String: Any] }

    static func array(_ value: Any?) -> [Any]? { value as? [Any] }

    static func data(_ value: Any?) -> Data? { value as? Data }

    static func describe(_ value: Any) -> String {
        switch value {
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "true" : "false" }
            return n.stringValue
        case let s as String:
            return s
        case let d as Data:
            let shown = d.prefix(48).map { String(format: "%02x", $0) }.joined()
            return "<\(d.count) bytes: \(shown)\(d.count > 48 ? "…" : "")>"
        case let a as [Any]:
            return "[" + a.map(describe).joined(separator: ", ") + "]"
        case let d as [String: Any]:
            return "{" + d.keys.sorted().map { "\($0)=\(describe(d[$0]!))" }.joined(separator: ", ") + "}"
        default:
            return String(describing: value)
        }
    }

    /// Flattens nested dictionaries ("BatteryData.DesignCapacity") and arrays of
    /// dictionaries ("FedDetails[0].FedVendorID"); scalar arrays stay on one line.
    static func flatten(_ dict: [String: Any], prefix: String = "") -> [RawEntry] {
        var out: [RawEntry] = []
        for key in dict.keys.sorted() {
            let path = prefix.isEmpty ? key : "\(prefix).\(key)"
            let value = dict[key]!
            if let sub = value as? [String: Any] {
                out += sub.isEmpty ? [RawEntry(key: path, value: "{}")] : flatten(sub, prefix: path)
            } else if let arr = value as? [Any], arr.contains(where: { $0 is [String: Any] }) {
                for (i, element) in arr.enumerated() {
                    if let sub = element as? [String: Any] {
                        out += flatten(sub, prefix: "\(path)[\(i)]")
                    } else {
                        out.append(RawEntry(key: "\(path)[\(i)]", value: describe(element)))
                    }
                }
            } else {
                out.append(RawEntry(key: path, value: describe(value)))
            }
        }
        return out
    }
}
