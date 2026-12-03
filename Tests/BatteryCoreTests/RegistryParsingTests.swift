import Foundation
import Testing
@testable import BatteryCore

struct RegistryParsingTests {
    @Test func macOS27FixtureOnBattery() throws {
        let b = BatteryRegistryParser.parse(try Fixtures.batteryOnBattery())
        #expect(b.isInstalled)
        #expect(b.displayPercent == 93)
        #expect(b.cycleCount == 283)
        #expect(b.designCycleCount == 1000)
        #expect(b.designMAh == 6075)
        #expect(b.fullChargeMAh == 5025)
        #expect(b.nominalMAh == 5175)
        #expect(b.rawCurrentMAh == 4423)
        #expect(b.voltageMV == 12292)
        #expect(b.amperageMA == -1123)
        #expect(b.temperatureC == nil)  // macOS 27 dropped it from the registry
        #expect(b.externalConnected == false)
        #expect(b.isCharging == false)
        #expect(b.timeToEmptyMin == 192)
        #expect(b.timeToFullMin == nil)  // 65535 means unavailable
        #expect(b.deviceName == "bq40z651")
        #expect(b.serial == "TESTSERIAL0000001")
        #expect(b.bestAdapterIndex == 0)
        #expect(b.notChargingReason == 128)
        let mfr = try #require(b.manufacturerData)
        #expect(mfr.firmwareVersionHex == "0x00000b00")
        #expect(mfr.hardwareRevisionHex == "0x0100")
        #expect(mfr.cellRevisionHex == "0x4814")
        #expect(mfr.subfields == ["1914", "00B", "ATL"])
        #expect(mfr.cellVendor == "ATL")
        #expect(b.adapter == nil)  // only {FamilyCode = 0} while unplugged
        #expect(b.telemetry?.systemLoadW == 13.506)
        #expect(b.telemetry?.batteryPowerW == -13.506)
        #expect(b.updateTime == Date(timeIntervalSince1970: 1_796_254_583))
        #expect(b.ports.count == 4)
        #expect(b.ports[0].powerState == 255)
        #expect(!b.ports[0].isPowerActive)
        #expect(b.ports[0].pdos.count == 5)
        #expect(b.ports[0].contract?.objectPosition == 4)
        #expect(b.fed.count == 4)
    }

    @Test func healthPercentages() throws {
        let b = BatteryRegistryParser.parse(try Fixtures.batteryOnBattery())
        let measured = try #require(b.measuredHealthPercent)
        let nominal = try #require(b.nominalHealthPercent)
        #expect(abs(measured - 82.72) < 0.01)
        #expect(abs(nominal - 85.19) < 0.01)
        #expect(abs((b.trueChargePercent ?? 0) - 88.02) < 0.01)
    }

    @Test func legacyTopLevelLayout() {
        let wrappedMinus1000 = NSNumber(value: UInt64(18_446_744_073_709_550_616))  // registry wrap of −1000
        let props: [String: Any] = [
            "DesignCapacity": 5000, "AppleRawMaxCapacity": 4500, "AppleRawCurrentCapacity": 2250,
            "NominalChargeCapacity": 4600, "CurrentCapacity": 50, "MaxCapacity": 100,
            "Temperature": 3012, "CycleCount": 10, "Amperage": wrappedMinus1000,
            "AvgTimeToFull": 45, "ExternalConnected": true,
        ]
        let b = BatteryRegistryParser.parse(props)
        #expect(b.designMAh == 5000)
        #expect(b.fullChargeMAh == 4500)
        #expect(b.rawCurrentMAh == 2250)
        #expect(b.nominalMAh == 4600)
        #expect(b.displayPercent == 50)
        #expect(b.temperatureC == 30.12)
        #expect(b.amperageMA == -1000)
        #expect(b.timeToFullMin == 45)
        #expect(b.externalConnected == true)
    }

    @Test func intelStyleCapacitiesInMAh() {
        let b = BatteryRegistryParser.parse(["CurrentCapacity": 2250, "MaxCapacity": 4500])
        #expect(b.displayPercent == 50)
        #expect(b.fullChargeMAh == 4500)
    }

    @Test func adapterDetailsFull() throws {
        let dict: [String: Any] = [
            "Name": "96W USB-C Power Adapter", "Manufacturer": "Apple Inc.", "Model": "0x7019",
            "SerialString": "ABC", "FwVersion": "01080049", "HwVersion": "1.0", "Description": "pd charger",
            "Watts": 94, "AdapterVoltage": 20000, "Current": 4700, "FamilyCode": -536_854_528,
            "AdapterID": 0, "IsWireless": false, "UsbHvcHvcIndex": 3,
            "UsbHvcMenu": [
                ["Index": 0, "MaxVoltage": 5000, "MaxCurrent": 3000],
                ["Index": 1, "MaxVoltage": 9000, "MaxCurrent": 3000],
                ["Index": 2, "MaxVoltage": 15000, "MaxCurrent": 3000],
                ["Index": 3, "MaxVoltage": 20000, "MaxCurrent": 4700],
            ],
        ]
        let a = try #require(AdapterDetails.parse(dict))
        #expect(a.name == "96W USB-C Power Adapter")
        #expect(a.manufacturer == "Apple Inc.")
        #expect(a.serial == "ABC")
        #expect(a.watts == 94)
        #expect(a.voltageMV == 20000)
        #expect(a.currentMA == 4700)
        #expect(a.familyCode == -536_854_528)
        #expect(a.isWireless == false)
        #expect(a.hvcMenu.count == 4)
        #expect(a.hvcMenu[3] == HVCEntry(index: 3, maxVoltageMV: 20000, maxCurrentMA: 4700))
        #expect(a.hvcIndex == 3)
        #expect(Format.hex(a.familyCode) == "0xE0004000")
    }

    @Test func adapterDetailsEmptyWhenUnplugged() {
        #expect(AdapterDetails.parse(["FamilyCode": 0]) == nil)
        #expect(AdapterDetails.parse(nil) == nil)
    }

    @Test func noBatteryService() {
        let b = BatteryRegistryParser.parse(["BatteryInstalled": false])
        #expect(b.isInstalled == false)
        #expect(b.displayPercent == nil)
    }

    @Test func rawEntriesFlattenNestedValues() throws {
        let entries = BatteryRegistryParser.rawEntries(try Fixtures.batteryOnBattery())
        let keys = Set(entries.map(\.key))
        #expect(keys.contains("BatteryData.DesignCapacity"))
        #expect(keys.contains("FedDetails[0].FedVendorID"))
        #expect(entries.first(where: { $0.key == "ExternalConnected" })?.value == "false")
    }

    @Test func powerSourceDescription() {
        let s = PowerSourceState.parse(providingSource: "Battery Power", battery: [
            "Is Charging": false, "Current Capacity": 93, "Max Capacity": 100,
            "Time to Empty": -1, "Time to Full Charge": 0, "LPM Active": true,
        ])
        #expect(!s.isAC)
        #expect(s.hasBattery)
        #expect(s.timeToEmptyMin == nil)  // −1 = still calculating
        #expect(s.timeToFullMin == nil)
        #expect(s.lowPowerMode == true)
        #expect(PowerSourceState.parse(providingSource: "AC Power", battery: nil).isAC)
    }
}
