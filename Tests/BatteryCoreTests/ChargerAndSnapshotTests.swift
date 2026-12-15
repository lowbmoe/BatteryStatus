import Foundation
import Testing
@testable import BatteryCore

struct ChargerResolverTests {
    @Test func disconnectedHidesStalePDData() throws {
        let battery = BatteryRegistryParser.parse(try Fixtures.batteryOnBattery())
        #expect(battery.ports[0].activeRDO != 0)  // stale contract is still in the registry
        let c = ChargerResolver.resolve(connected: false, iops: nil, battery: battery, apple: nil)
        #expect(c == .disconnected)
        #expect(c.profiles.isEmpty)
    }

    @Test func connectedUsesPortControllerPDOs() throws {
        let battery = BatteryRegistryParser.parse(try Fixtures.batteryOnBattery())
        let c = ChargerResolver.resolve(connected: true, iops: nil, battery: battery, apple: nil)
        #expect(c.connected)
        #expect(c.portIndex == 0)
        #expect(c.profiles.count == 5)
        #expect(c.activeProfileIndex == 3)
        #expect(c.contract?.voltageMV == 20000)
        #expect(c.contract?.operatingCurrentMA == 3500)
        #expect(c.ratedW == nil)
        #expect(c.capabilityW == 100)  // largest fixed profile, not the power-limited PPS range
    }

    @Test func adapterDetailsTakePrecedence() {
        var iops = AdapterDetails()
        iops.name = "96W USB-C Power Adapter"
        iops.watts = 94
        iops.hvcMenu = [HVCEntry(index: 0, maxVoltageMV: 5000, maxCurrentMA: 3000),
                        HVCEntry(index: 1, maxVoltageMV: 20000, maxCurrentMA: 4700)]
        iops.hvcIndex = 1
        var apple = AppleReport()
        apple.charger = SPCharger(watts: 96, name: "other", manufacturer: "Apple Inc.")
        let c = ChargerResolver.resolve(connected: true, iops: iops, battery: nil, apple: apple)
        #expect(c.name == "96W USB-C Power Adapter")
        #expect(c.ratedW == 94)
        #expect(c.manufacturer == "Apple Inc.")  // filled from system_profiler
        #expect(c.profiles == [.fixed(voltageMV: 5000, maxCurrentMA: 3000), .fixed(voltageMV: 20000, maxCurrentMA: 4700)])
        #expect(c.activeProfileIndex == 1)
        #expect(c.capabilityW == 94)
    }

    @Test func vendorFromFedDetails() {
        var battery = BatteryInfo()
        battery.ports = [PortControllerEntry(index: 0, activeRDO: 0, pdoRaw: [], pdoCount: 0, eprPDOCount: 0, maxPowerMW: nil),
                         PortControllerEntry(index: 1, activeRDO: 1_199_929_814, pdoRaw: [134_320_428, 184_620, 307_500, 410_100],
                                             pdoCount: 4, eprPDOCount: 0, maxPowerMW: 94_000)]
        battery.fed = [FedEntry(index: 1, vendorID: 0x05AC, productID: 0x7019, pdSpecRevision: 3, externalConnected: true)]
        let c = ChargerResolver.resolve(connected: true, iops: nil, battery: battery, apple: nil)
        #expect(c.portIndex == 1)
        #expect(c.vendorName == "Apple")
        #expect(c.productID == 0x7019)
        #expect(c.pdSpecRevision == 3)
    }

    @Test func activePortWithZeroRDOBeatsStalePort0() {
        let stalePDOs = [134_320_428, 184_620, 307_500, 410_100, -911_987_356]
        let ankerPDOs = [142_709_036, 184_620, 307_500, 410_100, -1_059_311_004]
        var battery = BatteryInfo()
        // BestAdapterIndex is 0 (index into AppleRawAdapterDetails), even though physical port is #2.
        battery.bestAdapterIndex = 0
        battery.ports = [
            // Unplugged port 0 retaining stale RDO from a previous charger
            PortControllerEntry(index: 0, activeRDO: 1_199_929_814, pdoRaw: stalePDOs,
                                pdoCount: 4, eprPDOCount: 0, maxPowerMW: nil,
                                fetStatus: 0, loserReason: 1, pdState: 0, powerState: 0xFF),
            // Live 100 W Anker charger on port 2 with ActiveContractRdo == 0
            PortControllerEntry(index: 2, activeRDO: 0, pdoRaw: ankerPDOs,
                                pdoCount: 4, eprPDOCount: 0, maxPowerMW: 100_000,
                                fetStatus: 12, loserReason: 0, pdState: 5, powerState: 0xFF),
        ]
        battery.fed = [
            FedEntry(index: 0, vendorID: nil, productID: nil, pdSpecRevision: nil, externalConnected: false),
            FedEntry(index: 2, vendorID: 0x291A, productID: 0x2345, pdSpecRevision: 2, externalConnected: true),
        ]
        var iops = AdapterDetails()
        iops.watts = 100
        iops.voltageMV = 20000
        iops.currentMA = 5000
        iops.hvcIndex = 3
        let c = ChargerResolver.resolve(connected: true, iops: iops, battery: battery, apple: nil)
        #expect(c.portIndex == 2)
        #expect(c.vendorName == "Anker")
        #expect(c.productID == 0x2345)
        #expect(c.pdSpecRevision == 2)
        #expect(c.contract == nil)
        #expect(c.contractText == "20V × 5A")
        #expect(c.profiles.count == 5)
        #expect(c.activeProfileIndex == 3)
    }

    @Test func highestPowerActivePortWinsBetweenTwoActivePorts() {
        let pdos = [134_320_428, 184_620, 307_500, 410_100]
        var battery = BatteryInfo()
        battery.ports = [
            PortControllerEntry(index: 0, activeRDO: 1_199_929_814, pdoRaw: pdos,
                                pdoCount: 4, eprPDOCount: 0, maxPowerMW: nil,
                                fetStatus: 0, loserReason: 1, powerState: 0xFF),
            PortControllerEntry(index: 1, activeRDO: 1_199_929_814, pdoRaw: pdos,
                                pdoCount: 4, eprPDOCount: 0, maxPowerMW: 15_000,
                                fetStatus: 0, loserReason: 1, powerState: 0xFF),
            PortControllerEntry(index: 2, activeRDO: 1_199_929_814, pdoRaw: pdos,
                                pdoCount: 4, eprPDOCount: 0, maxPowerMW: 96_000,
                                fetStatus: 12, loserReason: 0, powerState: 0xFF),
        ]
        let c = ChargerResolver.resolve(connected: true, iops: nil, battery: battery, apple: nil)
        #expect(c.portIndex == 2)
    }

    @Test func activeNonPDPortHidesStaleUSBCPort() {
        let stalePDOs = [134_320_428, 184_620, 307_500, 410_100]
        var battery = BatteryInfo()
        battery.ports = [
            PortControllerEntry(index: 0, activeRDO: 1_199_929_814, pdoRaw: stalePDOs,
                                pdoCount: 4, eprPDOCount: 0, maxPowerMW: nil,
                                fetStatus: 0, loserReason: 1, powerState: 0xFF),
            PortControllerEntry(index: 3, activeRDO: 0, pdoRaw: [],
                                pdoCount: 0, eprPDOCount: 0, maxPowerMW: 140_000,
                                fetStatus: 12, loserReason: 0, powerState: 0xFF),
        ]
        var iops = AdapterDetails()
        iops.name = "140W USB-C Power Adapter"
        iops.watts = 140
        iops.hvcMenu = [HVCEntry(index: 0, maxVoltageMV: 28000, maxCurrentMA: 5000)]
        iops.hvcIndex = 0
        let c = ChargerResolver.resolve(connected: true, iops: iops, battery: battery, apple: nil)
        #expect(c.portIndex == 3)
        #expect(c.profiles == [.fixed(voltageMV: 28000, maxCurrentMA: 5000)])
        #expect(c.activeProfileIndex == 0)
    }

    @Test func eprActiveProfileIndexSkipsEmptySPRSlots() {
        let epr28VAVS: UInt32 = 0xD000_0000 | (280 << 17) | (150 << 8) | 140
        let rawSlots = [
            134_320_428, 184_620, 307_500, 410_100, -911_987_356,
            0, 0,
            Int(Int32(bitPattern: epr28VAVS)),
        ]
        let avsRDO: UInt32 = (8 << 28) | (1120 << 9) | 100
        var battery = BatteryInfo()
        battery.bestAdapterIndex = 0
        battery.ports = [
            PortControllerEntry(index: 0, activeRDO: avsRDO, pdoRaw: rawSlots,
                                pdoCount: 4, eprPDOCount: 1, maxPowerMW: 140_000, powerState: 1),
        ]
        let c = ChargerResolver.resolve(connected: true, iops: nil, battery: battery, apple: nil)
        #expect(c.profiles.count == 6)
        #expect(c.activeProfileIndex == 5)
        #expect(c.contract?.voltageMV == 28000)
        #expect(c.contract?.operatingCurrentMA == 5000)
    }
}

struct SnapshotTests {
    @Test func slowFallbackWhenSMCUnavailable() throws {
        let battery = BatteryRegistryParser.parse(try Fixtures.batteryOnBattery())
        let s = Snapshot.build(smcSample: nil, battery: battery, powerSource: nil, iopsAdapter: nil, apple: nil)
        let live = try #require(s.live)
        #expect(!live.isLive)
        #expect(live.systemW == 13.506)
        #expect(live.batteryW == -13.506)
        #expect(s.flow.state == .onBattery)
        #expect(!s.charger.connected)
        #expect(s.systemTimeEstimateMin == 192)
    }

    @Test func smcValuesWinAndGapsAreFilled() throws {
        let battery = BatteryRegistryParser.parse(try Fixtures.batteryOnBattery())
        let smc = LiveSample(time: Date(), systemW: 22.8, batteryW: -22.7, batteryTempsC: [30.2, 30.2, 30.1], isLive: true)
        var ps = PowerSourceState(providingSource: "Battery Power", hasBattery: true)
        ps.timeToEmptyMin = 150
        let s = Snapshot.build(smcSample: smc, battery: battery, powerSource: ps, iopsAdapter: nil, apple: nil)
        let live = try #require(s.live)
        #expect(live.isLive)
        #expect(live.systemW == 22.8)
        #expect(live.batteryV == 12.292)  // filled from the registry
        #expect(s.systemTimeEstimateMin == 150)  // IOPS estimate preferred
    }

    @Test func powerSourceOverridesRegistryConnection() {
        var battery = BatteryInfo()
        battery.externalConnected = false
        let ps = PowerSourceState(providingSource: "AC Power", hasBattery: true)
        #expect(Snapshot.isConnected(powerSource: ps, battery: battery) == true)
        #expect(Snapshot.isConnected(powerSource: nil, battery: battery) == false)
        #expect(Snapshot.isConnected(powerSource: nil, battery: nil) == nil)
    }

    @Test func powerFlowLossClampsNegativeSkewAndComputesEfficiency() throws {
        // Negative sampling skew clamps to 0.0 W so the UI row stays stable.
        let skewed = PowerFlow.derive(systemW: 19.2, adapterW: 82.8, batteryW: 64.6, connected: true)
        #expect(try #require(skewed.otherW) < 0)
        #expect(skewed.lossW == 0)
        #expect(skewed.efficiencyPercent == 100)

        let normal = PowerFlow.derive(systemW: 18.7, adapterW: 83.2, batteryW: 62.3, connected: true)
        #expect(abs((normal.lossW ?? 0) - 2.2) < 0.01)
        #expect(abs((normal.efficiencyPercent ?? 0) - (81.0 / 83.2 * 100)) < 0.05)

        let onBat = PowerFlow.derive(systemW: 15.0, adapterW: nil, batteryW: -15.0, connected: false)
        #expect(onBat.lossW == nil)
        #expect(onBat.efficiencyPercent == nil)
    }

    @Test func ioPortParserAndChargerMergeEnrichPortAndVoltageDrop() throws {
        // Non-power port (HDMI) is ignored.
        let hdmi = IOPortParser.parse(portProps: [
            "PortTypeDescription": "HDMI",
            "PortNumber": 1,
            "FeaturesSupported": [],
        ])
        #expect(hdmi == nil)

        // Real Port-USB-C@3 + SOP properties from Anker 100W charger.
        let vdo0 = Data([0x1A, 0x29, 0xC0, 0x01]) // 0x01C0291A
        let vdo1 = Data([0x00, 0x00, 0x00, 0x00])
        let vdo2 = Data([0x0C, 0x00, 0x45, 0x23])
        let vdo3 = Data([0x00, 0x00, 0x00, 0x40])
        let port3 = try #require(IOPortParser.parse(
            portProps: [
                "PortTypeDescription": "USB-C",
                "PortNumber": 3,
                "PortDescription": "Port-USB-C@3",
                "FeaturesSupported": ["TRM", "Power In"],
                "ConnectionActive": true,
                "PlugOrientation": 2,
                "ActiveCable": false,
                "OpticalCable": false,
                "ConnectionCount": 58,
                "Plug Event Count": 120,
                "Overcurrent Count": 0,
                "FW Version": Data([0x00, 0x70, 0x21, 0x00]),
                "Status Reg": Data([0x1D, 0x90, 0x0C, 0x10]),
                "Data Status Reg": Data([0x83, 0x00, 0x00, 0x00, 0x00]),
            ],
            parentRID: 2,
            ccProps: ["Active": true, "Vendor ID (SOP)": 10522, "Product ID (SOP)": 9029],
            sopProps: [
                "Vendor ID": 10522,
                "Product ID": 9029,
                "Specification Revision": 3,
                "Metadata": ["bcdDevice": 12, "VDOs": [vdo0, vdo1, vdo2, vdo3]],
            ]))
        #expect(port3.displayName == "USB-C #3")
        #expect(port3.orientationText == "CC2")
        #expect(port3.fwVersionHex == "0x00217000")
        #expect(port3.statusPortRole == "Sink")
        #expect(port3.statusDataRole == "UFP")
        #expect(port3.statusRegHex == "0x100C901D")
        #expect(port3.dataStatusRegHex == "0x0000000083")
        #expect(port3.sop?.identityHeader?.productTypeName == "Power Brick")
        #expect(port3.sop?.bcdDevice == 12)

        let magSafe = try #require(IOPortParser.parse(
            portProps: [
                "PortTypeDescription": "MagSafe 3",
                "PortNumber": 1,
                "PortDescription": "Port-MagSafe 3@1",
                "FeaturesSupported": ["Power In"],
                "ConnectionActive": false,
            ],
            parentRID: 5))
        #expect(magSafe.displayName == "MagSafe 3")

        var battery = BatteryInfo()
        battery.powerDistribution = PowerDistributionInfo(chargingAllowed: true, inputCurrentMA: 4460,
                                                          inputPowerMW: 89_200, inputVoltageMV: 20_000, ratioPercent: 100)
        battery.chargerController = ChargerControllerInfo(isCharging: true, externalChargeCapable: true,
                                                          notChargingReason: 0, slowChargingReason: 0,
                                                          pmuConfigurationMA: 4460, pmuConfiguredMA: 4480,
                                                          timeThermallyLimitedSec: 0)
        battery.ports = [
            PortControllerEntry(index: 0, activeRDO: 0, pdoRaw: [], pdoCount: 0, eprPDOCount: 0, maxPowerMW: nil, fetStatus: 0, loserReason: 1),
            PortControllerEntry(index: 1, activeRDO: 0, pdoRaw: [], pdoCount: 0, eprPDOCount: 0, maxPowerMW: nil, fetStatus: 0, loserReason: 1),
            PortControllerEntry(index: 2, activeRDO: 0, pdoRaw: [142_709_036, 184_620, 307_500, 410_100, -1_059_311_004],
                                pdoCount: 4, eprPDOCount: 0, maxPowerMW: 100_000, fetStatus: 12, loserReason: 0, pdState: 5,
                                capMismatch: false, fwVersion: 2_191_360, attachCount: 4, detachCount: 2, srcTypes: 7),
            PortControllerEntry(index: 3, activeRDO: 0, pdoRaw: [], pdoCount: 0, eprPDOCount: 0, maxPowerMW: nil, fetStatus: 0, loserReason: 1),
        ]
        battery.fed = [
            FedEntry(index: 2, vendorID: 0x291A, productID: 0x2345, pdSpecRevision: 2, externalConnected: true, dualRolePower: false, portPowerRole: 0),
        ]
        let port1 = PhysicalPortInfo(rid: 0, portType: "USB-C", portNumber: 1, portDescription: "Port-USB-C@1")
        let port2 = PhysicalPortInfo(rid: 1, portType: "USB-C", portNumber: 2, portDescription: "Port-USB-C@2")
        var iops = AdapterDetails()
        iops.watts = 100
        iops.voltageMV = 20000
        iops.currentMA = 5000
        iops.hvcIndex = 3

        let opts = PortSMCOptions(portIndex: 2, typeCRpCurrentMA: 3000, brickIDCurrentMA: 1500)
        let c = ChargerResolver.resolve(connected: true, iops: iops, battery: battery, apple: nil,
                                        ioPorts: [port1, port2, port3, magSafe], portOptions: opts)
        #expect(c.portName == "USB-C #3")
        #expect(c.orientationText == "CC2")
        #expect(c.statusPortRole == "Sink")
        #expect(c.statusDataRole == "UFP")
        #expect(c.detectedSourceModesText == "USB-PD · Type-C Rp (3A) · BrickID (1.5A)")
        #expect(c.bcdDevice == 12)
        #expect(c.partnerIdentity?.productTypeName == "Power Brick")
        #expect(c.sourceFlags?.eprModeCapable == true)
        #expect(c.powerDistribution?.inputPowerW == 89.2)
        #expect(c.allPorts.count == 4)
        #expect(c.allPorts[2].isActivePower)
        #expect(c.allPorts[2].name == "USB-C #3")
        #expect(abs((c.voltageDropV(liveV: 18.72) ?? 0) - (-1.28)) < 0.001)
    }

    @Test func chargeSessionTracksInputEnergyAndExtremes() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var session = ChargeSession(start: start)
        session.add(adapterW: 80, batteryW: 60, dt: 10, adapterV: 18.8, adapterA: 4.25)
        session.add(adapterW: 90, batteryW: 65, dt: 10, adapterV: 18.6, adapterA: 4.84)
        #expect(session.peakInputW == 90)
        #expect(session.peakCurrentA == 4.84)
        #expect(session.minVoltageV == 18.6)
        #expect(session.peakVoltageV == 18.8)
        #expect(abs(session.energyFromAdapterWh - (170 * 10.0 / 3600)) < 0.0001)
        #expect(abs(session.energyIntoBatteryWh - (125 * 10.0 / 3600)) < 0.0001)
        #expect(session.durationMinutes(at: start.addingTimeInterval(185)) == 3)
    }

    @Test func powerOutAndCableEMarkerResolveWhileOnBatteryAndSimultaneousCharging() throws {
        // Parse AppleSmartBattery with live PowerOutDetails (Mac sourcing 10.37 W to Pixel 11 Pro on Port 3)
        let rawBattery: [String: Any] = [
            "BatteryInstalled": true,
            "CurrentCapacity": 33,
            "MaxCapacity": 100,
            "ExternalConnected": false,
            "PortControllerInfo": [
                ["PortControllerFetStatus": 0, "PortControllerLoserReason": 1, "PortControllerPortPDO": []],
                ["PortControllerFetStatus": 0, "PortControllerLoserReason": 1, "PortControllerPortPDO": []],
                ["PortControllerFetStatus": 130, "PortControllerLoserReason": 1, "PortControllerAttachCount": 13, "PortControllerPortPDO": [906_072_154]],
                ["PortControllerFetStatus": 0, "PortControllerLoserReason": 1, "PortControllerPortPDO": []],
            ],
            "FedDetails": [
                ["FedVendorID": 0, "FedProductID": 0],
                ["FedVendorID": 0, "FedProductID": 0],
                ["FedVendorID": 6353, "FedProductID": 20193, "FedPdSpecRevision": 2, "FedDualRolePower": 1, "FedPortPowerRole": 1],
                ["FedVendorID": 0, "FedProductID": 0],
            ],
            "PowerOutDetails": [
                [
                    "PortIndex": 3,
                    "PortType": 0,
                    "PowerState": 0,
                    "ConfiguredVoltage": 5000,
                    "ConfiguredCurrent": 3000,
                    "PDPowermW": 15000,
                    "AdapterVoltage": 5184,
                    "Current": 2000,
                    "Watts": 10369,
                    "FilteredPower": 10325,
                    "USBWakePoolPowermW": 2500,
                    "USBSleepPoolPowermW": 0,
                    "VConnCurrent": 12,
                    "VConnMaxCurrent": 330,
                    "VConnPower": 60,
                ],
            ],
        ]
        let battery = BatteryRegistryParser.parse(rawBattery)
        #expect(battery.powerOut.count == 1)
        #expect(battery.powerOut[0].portIndex == 3)
        #expect(battery.powerOut[0].livePowerW == 10.369)
        #expect(battery.powerOut[0].negotiatedPowerW == 15.0)

        // Build Port-USB-C@3 with Status Reg = 0x108280FD (Plug=1, Source=1, DFP=1, VCONN=1),
        // SOP (Google Pixel 11 Pro), SOP' (240W EPR USB4 cable), and USB2 child.
        func le(_ word: UInt32) -> Data {
            Data([UInt8(word & 0xFF), UInt8((word >> 8) & 0xFF), UInt8((word >> 16) & 0xFF), UInt8((word >> 24) & 0xFF)])
        }
        let sopPrimeVDO0: UInt32 = (3 << 27) | (3 << 21) | 0x05AC
        let sopPrimeVDO3: UInt32 = (2 << 18) | (1 << 17) | (1 << 13) | (3 << 9) | (2 << 5) | 3
        let port3 = try #require(IOPortParser.parse(
            portProps: [
                "PortTypeDescription": "USB-C",
                "PortNumber": 3,
                "PortDescription": "Port-USB-C@3",
                "FeaturesSupported": ["TRM", "Power In"],
                "ConnectionActive": true,
                "PlugOrientation": 2,
                "Status Reg": Data([0xFD, 0x80, 0x82, 0x10]),
            ],
            parentRID: 2,
            ccProps: ["Active": true],
            sopProps: [
                "Vendor ID": 6353,
                "Product ID": 20193,
                "Specification Revision": 3,
                "Metadata": ["VDOs": [le(0xD140_18D1)]],
            ],
            sopPrimeProps: [
                "Vendor ID": 0x05AC,
                "Product ID": 0x7204,
                "Specification Revision": 3,
                "Product Type Description": "Passive Cable",
                "Metadata": ["VDOs": [le(sopPrimeVDO0), le(0), le(0x7204_0001), le(sopPrimeVDO3)]],
            ],
            usbProps: [
                "Active": true,
                "Product": "Pixel 11 Pro",
                "Manufacturer": "Google",
                "Vendor ID": 6353,
                "Product ID": 20199,
                "GenerationDescription": "USB 2.0",
                "DataRateDescription": "480 Mbps (High Speed)",
            ]))
        #expect(port3.statusPortRole == "Source")
        #expect(port3.statusDataRole == "DFP")
        #expect(port3.statusVconnActive == true)
        #expect(port3.cableSOPPrime?.cableVDO?.maxPowerW == 240)
        #expect(port3.usbDevice?.productName == "Pixel 11 Pro")

        let port1 = PhysicalPortInfo(rid: 0, portType: "USB-C", portNumber: 1, portDescription: "Port-USB-C@1")
        let port2 = PhysicalPortInfo(rid: 1, portType: "USB-C", portNumber: 2, portDescription: "Port-USB-C@2")
        let magSafe = PhysicalPortInfo(rid: 5, portType: "MagSafe 3", portNumber: 1, portDescription: "Port-MagSafe 3@1")

        let snap = Snapshot.build(smcSample: nil, battery: battery, powerSource: nil,
                                  iopsAdapter: nil, apple: nil,
                                  ioPorts: [port1, port2, port3, magSafe])
        // Charger remains disconnected (no stale PD input), while powerOut & ports are populated.
        #expect(snap.charger == .disconnected)
        #expect(snap.powerOut.count == 1)
        let out = try #require(snap.powerOut.first)
        #expect(out.portName == "USB-C #3")
        #expect(out.titleText == "Pixel 11 Pro")
        #expect(out.livePowerW == 10.369)
        #expect(out.negotiatedContractText == "5V × 3A (15 W)")
        #expect(out.roleSummary == "Source · DFP · VCONN")
        #expect(out.cableVDO?.maxPowerW == 240)
        #expect(out.cableVendorName == "Apple")
        #expect(snap.totalPowerOutW == 10.369)
        #expect(snap.ports.count == 4)
        #expect(snap.ports[2].isPowerOut)
        #expect(snap.ports[2].deviceName == "Pixel 11 Pro")
        #expect(snap.ports[2].cableCompactSummary == "240W EPR · 40G")
        #expect(!snap.ports[3].isPowerOut)  // MagSafe #1 never collides with PowerOutDetails
    }

    @Test func multipleSimultaneousPowerOutPortsAndFedSentinelFiltering() throws {
        let rawBattery: [String: Any] = [
            "BatteryInstalled": true,
            "CurrentCapacity": 99,
            "MaxCapacity": 100,
            "ExternalConnected": false,
            "PortControllerInfo": [
                ["PortControllerFetStatus": 130, "PortControllerLoserReason": 1, "PortControllerPortPDO": []],
                ["PortControllerFetStatus": 0, "PortControllerLoserReason": 1, "PortControllerPortPDO": []],
                ["PortControllerFetStatus": 0, "PortControllerLoserReason": 1, "PortControllerPortPDO": []],
                ["PortControllerFetStatus": 0, "PortControllerLoserReason": 1, "PortControllerPortPDO": []],
            ],
            "FedDetails": [
                ["FedVendorID": 6353, "FedProductID": 20193, "FedPdSpecRevision": 2, "FedDualRolePower": 1, "FedPortPowerRole": 1,
                 "FedRemainingCapacity": 65535, "FedDesignCapacity": 0, "FedStateOfCharge": 0],
                ["FedVendorID": 0, "FedProductID": 0],
                ["FedVendorID": 0, "FedProductID": 0, "FedPdSpecRevision": 2, "FedDualRolePower": 1, "FedPortPowerRole": 1,
                 "FedRemainingCapacity": 65535, "FedDesignCapacity": 65535, "FedStateOfCharge": 0],
                ["FedVendorID": 0, "FedProductID": 0],
            ],
            "PowerOutDetails": [
                ["PortIndex": 1, "ConfiguredVoltage": 5000, "ConfiguredCurrent": 3000, "PDPowermW": 15000,
                 "AdapterVoltage": 5202, "Current": 2346, "Watts": 12204, "VConnCurrent": 1, "VConnPower": 6],
                ["PortIndex": 3, "ConfiguredVoltage": 5000, "ConfiguredCurrent": 3000, "PDPowermW": 15000,
                 "AdapterVoltage": 5173, "Current": 2985, "Watts": 15443, "VConnCurrent": 0, "VConnPower": 0],
            ],
        ]
        let battery = BatteryRegistryParser.parse(rawBattery)
        // 65535 sentinel values must be filtered out instead of reported as partner battery capacities.
        #expect(battery.fed[0].partnerRemainingMAh == nil)
        #expect(battery.fed[2].partnerRemainingMAh == nil)
        #expect(battery.fed[2].partnerDesignMAh == nil)

        let p1 = PhysicalPortInfo(rid: 0, portType: "USB-C", portNumber: 1, portDescription: "Port-USB-C@1",
                                  connectionActive: true, plugOrientation: 1, statusReg: 0x1082_80ED,
                                  usbDevice: ConnectedUSBDevice(productName: "Pixel 11 Pro", manufacturer: "Google", vendorID: 6353, productID: 20199))
        let p2 = PhysicalPortInfo(rid: 1, portType: "USB-C", portNumber: 2, portDescription: "Port-USB-C@2")
        let p3 = PhysicalPortInfo(rid: 2, portType: "USB-C", portNumber: 3, portDescription: "Port-USB-C@3",
                                  connectionActive: true, plugOrientation: 2, statusReg: 0x1002_80FF,
                                  cableSOPPrime: USBPDPartnerIdentity(vendorID: 0x2B01, productID: 0x402B, specRevision: 3,
                                                                      productTypeDescription: "Passive Cable",
                                                                      vdos: [0x1860_2B01, 0, 0x402B_0000, 0x0008_4040]),
                                  usbDevice: ConnectedUSBDevice(productName: "OnePlus 13", manufacturer: "OnePlus", vendorID: 0x22D9, productID: 0x2769))
        let p4 = PhysicalPortInfo(rid: 5, portType: "MagSafe 3", portNumber: 1, portDescription: "Port-MagSafe 3@1")

        let snap = Snapshot.build(smcSample: nil, battery: battery, powerSource: nil,
                                  iopsAdapter: nil, apple: nil, ioPorts: [p1, p2, p3, p4])
        #expect(snap.powerOut.count == 2)
        #expect(snap.powerOut[0].portName == "USB-C #1")
        #expect(snap.powerOut[0].titleText == "Pixel 11 Pro")
        #expect(snap.powerOut[0].livePowerW == 12.204)
        #expect(snap.powerOut[0].cableVDO == nil)

        #expect(snap.powerOut[1].portName == "USB-C #3")
        #expect(snap.powerOut[1].titleText == "OnePlus 13")
        #expect(snap.powerOut[1].livePowerW == 15.443)
        #expect(snap.powerOut[1].cableVendorName == "ZMI")
        #expect(snap.powerOut[1].cableVDO?.maxPowerW == 100)

        #expect(abs((snap.totalPowerOutW ?? 0) - 27.647) < 0.001)
        #expect(snap.ports[0].isPowerOut && snap.ports[0].deviceName == "Pixel 11 Pro" && snap.ports[0].cableCompactSummary == "No eMarker")
        #expect(!snap.ports[1].isConnected)
        #expect(snap.ports[2].isPowerOut && snap.ports[2].deviceName == "OnePlus 13" && snap.ports[2].cableCompactSummary == "100W · USB 2.0")
        #expect(!snap.ports[3].isPowerOut)
    }

    @Test func liveSMCPowerOutOverridesStaleRegistryAndEvictsUnpluggedPortsImmediately() throws {
        // Registry still has stale Port 1 (12.2 W) from 20 s ago and has NOT yet populated newly plugged Port 3.
        var battery = BatteryInfo()
        battery.ports = [
            PortControllerEntry(index: 0, activeRDO: 0, pdoRaw: [], pdoCount: 0, eprPDOCount: 0, maxPowerMW: nil),
            PortControllerEntry(index: 1, activeRDO: 0, pdoRaw: [], pdoCount: 0, eprPDOCount: 0, maxPowerMW: nil),
            PortControllerEntry(index: 2, activeRDO: 0, pdoRaw: [], pdoCount: 0, eprPDOCount: 0, maxPowerMW: nil),
        ]
        battery.powerOut = [
            PowerOutEntry(portIndex: 1, configuredVoltageMV: 5000, configuredCurrentMA: 3000,
                          pdPowerMW: 15000, liveVoltageMV: 5202, liveCurrentMA: 2346, livePowerMW: 12204),
        ]

        // Live 1 Hz SMC reports: Port 1 is UNPLUGGED, Port 3 is newly plugged Source drawing 11.39 W (15 W budget).
        let liveSMC = [
            LivePortPowerOut(controllerIndex: 0, isPluggedIn: false, isSource: false),
            LivePortPowerOut(controllerIndex: 1, isPluggedIn: false, isSource: false),
            LivePortPowerOut(controllerIndex: 2, isPluggedIn: true, isSource: true,
                             liveVoltageMV: 5179, liveCurrentMA: 2199, livePowerMW: 11389,
                             pdPowerMW: 15000, usbWakePoolPowerMW: 12000, usbSleepPoolPowerMW: 7500),
        ]
        let ioPorts = [
            PhysicalPortInfo(rid: 0, portType: "USB-C", portNumber: 1, portDescription: "Port-USB-C@1", connectionActive: true),
            PhysicalPortInfo(rid: 1, portType: "USB-C", portNumber: 2, portDescription: "Port-USB-C@2"),
            PhysicalPortInfo(rid: 2, portType: "USB-C", portNumber: 3, portDescription: "Port-USB-C@3",
                             connectionActive: true, plugOrientation: 2, statusReg: 0x1002_80FF,
                             usbDevice: ConnectedUSBDevice(productName: "OnePlus 13", manufacturer: "OnePlus")),
        ]

        let snap = Snapshot.build(smcSample: nil, battery: battery, powerSource: nil,
                                  iopsAdapter: nil, apple: nil, ioPorts: ioPorts,
                                  livePowerOut: liveSMC)
        // Stale Port 1 is evicted immediately; live Port 3 appears immediately with 11.39 W & 5V × 3A (15 W).
        #expect(snap.powerOut.count == 1)
        let out = try #require(snap.powerOut.first)
        #expect(out.controllerIndex == 2)
        #expect(out.portName == "USB-C #3")
        #expect(out.titleText == "OnePlus 13")
        #expect(out.livePowerMW == 11389)
        #expect(out.negotiatedContractText == "5V × 3A (15 W)")
        #expect(!snap.ports[0].isConnected && !snap.ports[0].isPowerOut)
        #expect(snap.ports[2].isPowerOut && snap.ports[2].powerOutLiveMW == 11389)

        // When multi-port throttling drops live SMC D3JG from 15 W → 7.5 W while PowerOutDetails
        // still holds stale 5V × 3A (15 W), configured current recomputes to 1.5 A (not 3 A).
        battery.powerOut = [
            PowerOutEntry(portIndex: 3, configuredVoltageMV: 5000, configuredCurrentMA: 3000,
                          pdPowerMW: 15000, liveVoltageMV: 5180, liveCurrentMA: 2900, livePowerMW: 15022),
        ]
        let throttledSMC = [
            LivePortPowerOut(controllerIndex: 0, isPluggedIn: false, isSource: false),
            LivePortPowerOut(controllerIndex: 1, isPluggedIn: false, isSource: false),
            LivePortPowerOut(controllerIndex: 2, isPluggedIn: true, isSource: true,
                             liveVoltageMV: 5190, liveCurrentMA: 1470, livePowerMW: 7629, pdPowerMW: 7500),
        ]
        let throttledSnap = Snapshot.build(smcSample: nil, battery: battery, powerSource: nil,
                                           iopsAdapter: nil, apple: nil, ioPorts: ioPorts,
                                           livePowerOut: throttledSMC)
        #expect(throttledSnap.powerOut.first?.negotiatedContractText == "5V × 1.5A (7.5 W)")
    }
}
