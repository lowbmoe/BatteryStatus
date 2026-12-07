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

    @Test func decodeIdentityHeader() {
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
    }

    @Test func decodeCableVDOPassiveActiveEPRAndPD2() throws {
        // Passive Cable (UFP type 3) · 5A (bits 6:5 = 10b) · 50V (bits 10:9 = 11b) · EPR bit 17 ·
        // USB4 Gen 3 (011b) · ~1 m (latency 0001b) · USB-C (10b) · HW 1 / FW 2
        let passiveHeader: UInt32 = (3 << 27) | (3 << 21) | 0x05AC
        let epr240VDO: UInt32 = (1 << 28) | (2 << 24) | (2 << 18) | (1 << 17) | (1 << 13) | (3 << 9) | (2 << 5) | 3
        let epr240 = try #require(USBPD.decodeCableVDO(idHeader: passiveHeader, cableVDO: epr240VDO, specRevision: 3))
        #expect(!epr240.isActive)
        #expect(epr240.maxCurrentA == 5)
        #expect(epr240.maxVoltageV == 50)
        #expect(epr240.eprCapable)
        #expect(epr240.maxPowerW == 240)
        #expect(epr240.usbSpeed == "USB4 Gen 3 (40 Gbps)")
        #expect(epr240.latencyText == "~1 m")
        #expect(epr240.connectorType == "USB-C")
        #expect(epr240.hwVersion == 1 && epr240.fwVersion == 2)
        #expect(epr240.summary == "Passive · 5A · 50V (240W EPR) · USB4 Gen 3 (40 Gbps) · ~1 m")

        // Passive 100W 20V 5A USB 3.2 Gen 2 (~2 m)
        let spr100VDO: UInt32 = (2 << 18) | (2 << 13) | (0 << 9) | (2 << 5) | 2
        let spr100 = try #require(USBPD.decodeCableVDO(idHeader: passiveHeader, cableVDO: spr100VDO, specRevision: 3))
        #expect(!spr100.eprCapable)
        #expect(spr100.maxVoltageV == 20)
        #expect(spr100.maxPowerW == 100)
        #expect(spr100.latencyText == "~2 m")

        // PD 2.0 Passive Cable: bits [10:9] were SSTX directionality and must NOT decode as 50V EPR
        let pd2VDO: UInt32 = (2 << 18) | (1 << 13) | (3 << 9) | (2 << 5) | 1
        let pd2 = try #require(USBPD.decodeCableVDO(idHeader: passiveHeader, cableVDO: pd2VDO, specRevision: 2))
        #expect(!pd2.eprCapable)
        #expect(pd2.maxVoltageV == 20)
        #expect(pd2.maxPowerW == 100)
        #expect(pd2.usbSpeed == "USB 3.1 Gen 1 (5 Gbps)")

        // Active Cable (UFP type 4) with VBUS Through Cable = 1, SOP'' = 1, 5A, 50V, USB4 Gen 4
        let activeHeader: UInt32 = (4 << 27) | (3 << 21) | 0x2B89
        let active240VDO: UInt32 = (2 << 18) | (2 << 13) | (3 << 9) | (2 << 5) | (1 << 4) | (1 << 3) | 4
        let active240 = try #require(USBPD.decodeCableVDO(idHeader: activeHeader, cableVDO: active240VDO, specRevision: 3))
        #expect(active240.isActive)
        #expect(active240.vbusThroughCable)
        #expect(active240.sopDoublePrimePresent)
        #expect(active240.maxPowerW == 240)
        #expect(active240.usbSpeed == "USB4 Gen 4 (80 Gbps)")

        // Active Optical Cable (VBUS Through Cable = 0, latency 8 = ~100 m)
        let opticalVDO: UInt32 = (2 << 18) | (8 << 13) | (3 << 9) | (2 << 5) | (0 << 4) | 3
        let optical = try #require(USBPD.decodeCableVDO(idHeader: activeHeader, cableVDO: opticalVDO, specRevision: 3))
        #expect(!optical.vbusThroughCable)
        #expect(optical.maxCurrentA == nil)
        #expect(optical.maxPowerW == nil)
        #expect(optical.latencyText == "~100 m")

        // Non-cable ID Header (e.g. Power Brick) returns nil
        #expect(USBPD.decodeCableVDO(idHeader: 0x01C0_291A, cableVDO: epr240VDO) == nil)
    }

    @Test func usbVendorLookupCoversCuratedAndFullUSBIFDatabase() {
        #expect(USBVendor.databaseCount > 13_000)

        // Curated short names + official USB-IF registered names
        #expect(USBVendor.name(0x05AC) == "Apple")
        #expect(USBVendor.registeredName(0x05AC) == "Apple")
        #expect(USBVendor.name(0x291A) == "Anker")
        #expect(USBVendor.registeredName(0x291A) == "Anker Innovations Limited")
        #expect(USBVendor.name(0x22D9) == "OPPO")
        #expect(USBVendor.registeredName(0x22D9) == "GuangDong OPPO Mobile Telecommunications Corp., Ltd.")
        #expect(USBVendor.name(0x2A70) == "OnePlus")
        #expect(USBVendor.name(0x2D95) == "vivo")
        #expect(USBVendor.name(0x2717) == "Xiaomi")
        #expect(USBVendor.name(0x12D1) == "Huawei")
        #expect(USBVendor.name(0x2B89) == "UGREEN")
        #expect(USBVendor.name(0x315B) == "Baseus")
        #expect(USBVendor.name(0x2B01) == "ZMI")
        #expect(USBVendor.name(0x2E99) == "Hynetek")
        #expect(USBVendor.name(0x311C) == "Southchip")
        #expect(USBVendor.name(0x2E87) == "Injoinic")
        #expect(USBVendor.name(0x1A86) == "WCH")
        #expect(USBVendor.name(0x8086) == "Intel")

        // Uncurated entries fall back to trimmed USB-IF registered names
        #expect(USBVendor.registeredName(0x0001) == "Fry's Electronics - OBSOLETE")
        #expect(USBVendor.name(0x0001) == "Fry's Electronics")
        #expect(USBVendor.registeredName(0x3678) == "(Silkland) Shenzhen Guanhai Technology Co., Ltd.")
        #expect(USBVendor.name(0x3678) == "(Silkland) Shenzhen Guanhai Technology")
        #expect(USBVendor.registeredName(0xFFFF) == "Taiwan OEM - OBSOLETE")
        #expect(USBVendor.name(0xFFFF) == "Taiwan OEM")

        // Out-of-range and unassigned VIDs return nil
        #expect(USBVendor.name(0) == nil)
        #expect(USBVendor.name(-1) == nil)
        #expect(USBVendor.name(0x10000) == nil)
        #expect(USBVendor.registeredName(0x0005) == nil)

        // Every single record in USBVendorDatabase must be strictly sorted and binary-searchable
        var lineCount = 0
        var prevVID: Int = -1
        let raw = String(describing: USBVendorDatabase.packedEntries)
        for line in raw.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 1)
            #expect(parts.count == 2)
            guard let vid = Int(parts[0], radix: 16) else {
                Issue.record("Invalid hex VID in USBVendorDatabase: \(parts[0])")
                continue
            }
            #expect(vid > prevVID)
            #expect(USBVendor.registeredName(vid) == String(parts[1]))
            prevVID = vid
            lineCount += 1
        }
        #expect(lineCount == USBVendor.databaseCount)
    }
}
