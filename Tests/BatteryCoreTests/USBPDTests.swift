import Testing
@testable import BatteryCore

/// PDO / RDO words are real values from this Mac's PortControllerInfo.
struct USBPDTests {
    @Test(arguments: [
        (134_320_428, 5000, 3000),
        (184_620, 9000, 3000),
        (307_500, 15000, 3000),
        (410_100, 20000, 5000),
        (409_900, 20000, 3000),
    ])
    func fixedPDOs(raw: Int, voltageMV: Int, currentMA: Int) {
        #expect(USBPD.decodePDO(UInt32(raw)) == .fixed(voltageMV: voltageMV, maxCurrentMA: currentMA))
    }

    @Test func ppsFromNegativeRegistryValue() {
        // −911987356 is how the registry stores 0xC9A42D64
        let raw = UInt32(truncatingIfNeeded: -911_987_356)
        #expect(raw == 0xC9A4_2D64)
        #expect(USBPD.decodePDO(raw) == .pps(minVoltageMV: 4500, maxVoltageMV: 21000, maxCurrentMA: 5000, powerLimited: true))
        #expect(USBPD.decodePDO(UInt32(truncatingIfNeeded: -925_093_316))
                == .pps(minVoltageMV: 5000, maxVoltageMV: 11000, maxCurrentMA: 3000, powerLimited: true))
    }

    @Test func eprAVSAndBatteryAndVariable() {
        let avs: UInt32 = 0xD000_0000 | (280 << 17) | (150 << 8) | 140
        #expect(USBPD.decodePDO(avs) == .eprAVS(minVoltageMV: 15000, maxVoltageMV: 28000, pdpW: 140))
        let battery: UInt32 = 0x4000_0000 | (420 << 20) | (100 << 10) | 400
        #expect(USBPD.decodePDO(battery) == .battery(minVoltageMV: 5000, maxVoltageMV: 21000, maxPowerMW: 100_000))
        let variable: UInt32 = 0x8000_0000 | (240 << 20) | (100 << 10) | 300
        #expect(USBPD.decodePDO(variable) == .variable(minVoltageMV: 5000, maxVoltageMV: 12000, maxCurrentMA: 3000))
    }

    @Test func sparseEPRSlotsPreservePositionsAndDecodeAVSContract() throws {
        #expect(USBPD.decodePDO(0) == nil)
        let epr28VAVS: UInt32 = 0xD000_0000 | (280 << 17) | (150 << 8) | 140
        // 5 SPR PDOs, 2 empty SPR slots (indices 5 & 6), EPR AVS at slot 7 (object position 8).
        let rawSlots = [
            134_320_428, 184_620, 307_500, 410_100, -911_987_356,
            0, 0,
            Int(Int32(bitPattern: epr28VAVS)),
            0, 0, 0, 0, 0,
        ]
        let slots = USBPD.decodePDOSlots(rawSlots)
        #expect(slots.count == 13)
        #expect(slots[5] == nil)
        #expect(slots[6] == nil)
        #expect(slots[7] == .eprAVS(minVoltageMV: 15000, maxVoltageMV: 28000, pdpW: 140))

        let compact = USBPD.decodePDOs(rawSlots)
        #expect(compact.count == 6)
        #expect(compact[5] == .eprAVS(minVoltageMV: 15000, maxVoltageMV: 28000, pdpW: 140))

        // USB-PD 3.1 AVS RDO: pos 8, 28 V = 1120 × 25 mV, 5 A = 100 × 50 mA.
        let avsRDO: UInt32 = (8 << 28) | (1120 << 9) | 100
        let c = try #require(USBPD.decodeRDO(avsRDO, slots: slots))
        #expect(c.objectPosition == 8)
        #expect(c.voltageMV == 28000)
        #expect(c.operatingCurrentMA == 5000)
        #expect(c.operatingPowerMW == 140_000)
    }

    @Test func sprAVSRDOUses25mVStep() throws {
        let pdos: [PDObject] = [.sprAVS(maxCurrent15VMA: 3000, maxCurrent20VMA: 5000)]
        // 18.0 V = 720 × 25 mV, 3.0 A = 60 × 50 mA.
        let rdo: UInt32 = (1 << 28) | (720 << 9) | 60
        let c = try #require(USBPD.decodeRDO(rdo, pdos: pdos))
        #expect(c.voltageMV == 18000)
        #expect(c.operatingCurrentMA == 3000)
        #expect(c.operatingPowerMW == 54_000)
    }

    @Test func fixedRDOFromThisMac() throws {
        let pdos = USBPD.decodePDOs([134_320_428, 184_620, 307_500, 410_100, -911_987_356])
        #expect(pdos.count == 5)
        let c = try #require(USBPD.decodeRDO(1_199_929_814, pdos: pdos))  // 0x478579D6
        #expect(c.objectPosition == 4)
        #expect(c.voltageMV == 20000)
        #expect(c.operatingCurrentMA == 3500)
        #expect(c.maxCurrentMA == 4700)
        #expect(c.operatingPowerMW == 70000)
    }

    @Test func ppsRDO() throws {
        let pdos: [PDObject] = [.fixed(voltageMV: 5000, maxCurrentMA: 3000),
                                .pps(minVoltageMV: 3300, maxVoltageMV: 21000, maxCurrentMA: 5000, powerLimited: false)]
        let raw: UInt32 = (2 << 28) | (450 << 9) | 60
        let c = try #require(USBPD.decodeRDO(raw, pdos: pdos))
        #expect(c.objectPosition == 2)
        #expect(c.voltageMV == 9000)
        #expect(c.operatingCurrentMA == 3000)
        #expect(c.operatingPowerMW == 27000)
    }

    @Test func zeroRDOIsNoContract() {
        #expect(USBPD.decodeRDO(0, pdos: []) == nil)
    }

    @Test func summariesAndPower() {
        #expect(PDObject.fixed(voltageMV: 20000, maxCurrentMA: 5000).summary == "20V 5A")
        #expect(PDObject.fixed(voltageMV: 20000, maxCurrentMA: 4700).summary == "20V 4.7A")
        #expect(PDObject.pps(minVoltageMV: 4500, maxVoltageMV: 21000, maxCurrentMA: 5000, powerLimited: true).summary == "PPS 4.5–21V 5A")
        #expect(PDObject.fixed(voltageMV: 20000, maxCurrentMA: 5000).maxPowerMW == 100_000)
    }

    @Test func decodeSourceFlagsFromFixedPDO1() throws {
        // Real Anker 100W PDO #1: 142_709_036 = 0x0881912C (Unconstrained Power + EPR Capable)
        let anker = try #require(USBPD.decodeSourceFlags(UInt32(142_709_036)))
        #expect(anker.unconstrainedPower)
        #expect(anker.eprModeCapable)
        #expect(!anker.dualRolePower)
        #expect(anker.labels == ["Unconstrained Power", "EPR Capable"])

        // Real 96W PDO #1: 134_320_428 = 0x0801912C (Unconstrained Power only)
        let apple = try #require(USBPD.decodeSourceFlags(UInt32(134_320_428)))
        #expect(apple.unconstrainedPower)
        #expect(!apple.eprModeCapable)
        #expect(apple.labels == ["Unconstrained Power"])

        // Non-fixed / zero words return nil
        #expect(USBPD.decodeSourceFlags(0) == nil)
        #expect(USBPD.decodeSourceFlags(0xC9A4_2D64) == nil)
    }

    @Test func decodeIdentityHeaderAndCableVDO() throws {
        // Real Anker 100W SOP VDO[0]: <1a29c001> LE = 0x01C0291A
        let id = USBPD.decodeIdentityHeader(0x01C0_291A)
        #expect(id.vendorID == 0x291A)
        #expect(!id.usbHostCapable)
        #expect(!id.usbDeviceCapable)
        #expect(!id.modalOperation)
        #expect(id.dfpProductType == 3)
        #expect(id.productTypeName == "Power Brick")
        #expect(id.connectorType == 2)
        #expect(id.connectorTypeName == "USB-C Receptacle")

        // Passive EPR 240W 5A USB4 Gen 3 cable eMarker (UFP type 3, EPR bit 11, 5A bits 6:5=2, speed 3)
        let passiveHeader: UInt32 = (3 << 27) | 0x05AC
        let passiveVDO: UInt32 = (1 << 11) | (2 << 5) | 3
        let cable = try #require(USBPD.decodeCableVDO(idHeader: passiveHeader, cableVDO: passiveVDO))
        #expect(!cable.isActive)
        #expect(cable.maxCurrentA == 5)
        #expect(cable.eprCapable)
        #expect(cable.maxPowerW == 240)
        #expect(cable.usbSpeed == "USB4 Gen 3")
        #expect(cable.summary == "Passive · 5A · EPR 240W · USB4 Gen 3")
    }
}
