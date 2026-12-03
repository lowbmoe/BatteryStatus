import Foundation
import Testing
@testable import BatteryCore

struct AppleTelemetryTests {
    @Test func adapterFamilyCodeDecodingAndWirelessTable() {
        #expect(AdapterFamilyCode.name(Int(Int32(bitPattern: 0xE000_400A))) == "USB-C PD")
        #expect(AdapterFamilyCode.name(Int(Int32(bitPattern: 0xE000_4009))) == "USB-C")
        #expect(AdapterFamilyCode.name(Int(Int32(bitPattern: 0xE000_4008))) == "USB-C Brick")
        #expect(AdapterFamilyCode.name(Int(Int32(bitPattern: 0xE000_4000))) == "USB Host")
        #expect(AdapterFamilyCode.name(Int(Int32(bitPattern: 0xE000_02C7))) == "Unsupported")
        #expect(AdapterFamilyCode.name(Int(Int32(bitPattern: 0xE002_4000))) == "AC / MagSafe")
        #expect(AdapterFamilyCode.name(Int(Int32(bitPattern: 0xE002_4005))) == "External Wired")
        #expect(AdapterFamilyCode.name(Int(Int32(bitPattern: 0xE002_4001))) == "Wireless")
        #expect(AdapterFamilyCode.name(0x1234_5678) == nil)

        // External1..4 and External6..8 are wireless; External5 (0xE0024005) is wired.
        for code: UInt32 in [0xE002_4001, 0xE002_4002, 0xE002_4003, 0xE002_4004,
                             0xE002_4006, 0xE002_4007, 0xE002_4008] {
            #expect(AdapterFamilyCode.isWireless(Int(Int32(bitPattern: code))))
        }
        #expect(!AdapterFamilyCode.isWireless(Int(Int32(bitPattern: 0xE002_4005))))
        #expect(!AdapterFamilyCode.isWireless(Int(Int32(bitPattern: 0xE002_4000))))
        #expect(!AdapterFamilyCode.isWireless(Int(Int32(bitPattern: 0xE000_400A))))

        #expect(Format.familyCode(Int(Int32(bitPattern: 0xE000_400A))) == "USB-C PD")
        #expect(Format.familyCode(0x1234_5678) == "0x12345678")
        #expect(Format.familyCode(nil) == Format.dash)
    }

    @Test func notChargingAndSlowChargingReasonDecoding() {
        #expect(NotChargingReasons(0).summary == "None")
        #expect(NotChargingReasons(0x0000_0001).summary == "Fully Charged")
        #expect(NotChargingReasons(0x0000_0080).summary == "Disconnected")
        #expect(NotChargingReasons(0x0000_4000).summary == "SetBatt Hold")
        #expect(NotChargingReasons(0x0100_0000).summary == "Charge Limit Reached")
        #expect(NotChargingReasons(0x0800_0000).summary == "Shipping Charge Limit")

        // Mixed known + unknown SMC bits keep the unknown remainder in hex.
        let mixed = NotChargingReasons(0x0800_4002)
        #expect(mixed.contains(.setBattHold))
        #expect(mixed.contains(.shippingChargeLimit))
        #expect(mixed.unknownBits == 0x0000_0002)
        #expect(mixed.summary == "SetBatt Hold, Shipping Charge Limit, 0x00000002")

        #expect(Format.notChargingReason(nil) == Format.dash)
        #expect(Format.notChargingReason(128) == "Disconnected")
        #expect(Format.slowChargingReason(nil) == Format.dash)
        #expect(Format.slowChargingReason(0) == "None")
        #expect(Format.slowChargingReason(2) == "Slow Charger")
    }

    @Test func manufacturerDataBoundsSafety() {
        #expect(BatteryManufacturerData.parse(nil) == nil)
        #expect(BatteryManufacturerData.parse(Data([0, 1, 2])) == nil)

        // Minimal 10-byte header with no trailing ASCII fields.
        let headerOnly = Data([0x00, 0x01, 0x00, 0x02, 0x0b, 0x00, 0x01, 0x00, 0x48, 0x14])
        let parsed = BatteryManufacturerData.parse(headerOnly)
        #expect(parsed?.packLotCode == 0x0001)
        #expect(parsed?.pcbLotCode == 0x0002)
        #expect(parsed?.firmwareVersionHex == "0x00000b00")
        #expect(parsed?.hardwareRevisionHex == "0x0100")
        #expect(parsed?.cellRevisionHex == "0x4814")
        #expect(parsed?.subfields.isEmpty == true)
        #expect(parsed?.cellVendor == nil)
    }

    @Test func rawKeyDescriptionsCoverSMCAndNestedKeys() {
        for key in SMCKey.all {
            #expect(RawKeyDescriptions.describe(key: key) != nil, "Missing description for SMC key \(key)")
        }
        #expect(RawKeyDescriptions.describe(key: "PSTR") == "System total power draw (W)")
        #expect(RawKeyDescriptions.describe(key: "ChargerData.NotChargingReason")?.contains("CHNC") == true)
        #expect(RawKeyDescriptions.describe(key: "PowerDistribution.IPDRatioOverride")?.contains("CIPR") == true)
        #expect(RawKeyDescriptions.describe(key: "FedDetails[2].FedExternalConnected")?.contains("D<p>Ep") == true)
        #expect(RawKeyDescriptions.describe(key: "PortControllerInfo[0].PortControllerPowerState")?.contains("255") == true)
        #expect(RawKeyDescriptions.describe(key: "PortControllerInfo[1].PortControllerIrqCntPlg")?.contains("plug") == true)
        #expect(RawKeyDescriptions.describe(key: "FamilyCode")?.contains("USB-C PD") == true)
        #expect(RawEntry(key: "PDTR", value: "0").descriptionText == "DC-in charger input power (W)")
        #expect(RawKeyDescriptions.describe(key: "Current", section: .iopsBattery)?.contains("Battery") == true)
        #expect(RawKeyDescriptions.describe(key: "Current", section: .iopsCharger)?.contains("adapter") == true)
        #expect(RawKeyDescriptions.describe(key: "UnknownCustomKey123") == nil)
        #expect(Format.pdRevision(0) == "1.0")
        #expect(Format.pdRevision(1) == "2.0")
        #expect(Format.pdRevision(2) == "3.0")
        #expect(Format.pdRevision(nil) == nil)
    }
}
