import Foundation
@testable import BatteryCore

enum Fixtures {
    static func url(_ name: String, _ ext: String) -> URL {
        guard let url = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures") else {
            fatalError("missing fixture \(name).\(ext)")
        }
        return url
    }

    /// AppleSmartBattery properties captured on MacBookPro18,3 / macOS 27.2.1, on battery, serial scrubbed.
    static func batteryOnBattery() throws -> [String: Any] {
        let data = try Data(contentsOf: url("battery-macos27-onbattery", "plist"))
        return try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: Any]
    }

    static func systemProfilerOnBattery() throws -> Data {
        try Data(contentsOf: url("systemprofiler-onbattery", "json"))
    }
}
