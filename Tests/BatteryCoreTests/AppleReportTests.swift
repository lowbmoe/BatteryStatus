import Foundation
import Testing
@testable import BatteryCore

struct AppleReportTests {
    @Test func fixtureOnBattery() throws {
        let r = try #require(AppleReport.parse(try Fixtures.systemProfilerOnBattery()))
        #expect(r.maxCapacityPercent == 87)
        #expect(r.condition == "Good")
        #expect(r.cycleCount == 283)
        #expect(r.stateOfCharge == 93)
        #expect(r.deviceName == "bq40z651")
        #expect(r.firmwareVersion == "0x00000b00")
        #expect(r.cellRevision == "0x4814")
        #expect(r.charger?.connected == false)
    }

    @Test func chargerSection() throws {
        let json = """
        {"SPPowerDataType":[{"_name":"sppower_ac_charger_information",
          "sppower_battery_charger_connected":"TRUE","sppower_battery_is_charging":"TRUE",
          "sppower_ac_charger_watts":"96","sppower_ac_charger_name":"96W USB-C Power Adapter",
          "sppower_ac_charger_manufacturer":"Apple Inc.","sppower_ac_charger_family":"0xe000400a"}]}
        """
        let r = try #require(AppleReport.parse(Data(json.utf8)))
        let c = try #require(r.charger)
        #expect(c.connected == true)
        #expect(c.charging == true)
        #expect(c.watts == 96)
        #expect(c.name == "96W USB-C Power Adapter")
        #expect(c.family == "0xe000400a")
        #expect(c.fields.contains(RawEntry(key: "sppower_ac_charger_watts", value: "96")))
    }

    @Test func garbageIsNil() {
        #expect(AppleReport.parse(Data("not json".utf8)) == nil)
    }
}
