import BatteryCore
import Foundation

/// Plain-text rendering for the CLI.
enum Report {
    static func summary(_ s: Snapshot, profilerRequested: Bool) -> String {
        var lines: [(String, String)] = []
        let live = s.live
        let slow = live?.isLive == false ? " (slow ~1-min updates)" : ""

        var state = Format.stateText(s.flow.state)
        if let p = s.displayPercent {
            state += " · \(p)%"
            if let t = live?.stateOfChargePercent ?? s.battery?.trueChargePercent, Int(t.rounded()) != p {
                state += " (true \(Format.percent(t)))"
            }
        }
        if let t = s.timeEstimateText { state += " · \(t)" }
        lines.append(("Status", state))

        lines.append(("Power", powerLine(s.flow) + slow))

        if let live {
            var b = "\(Format.volts(live.batteryV)) · \(Format.amps(live.batteryA, signed: true))"
            if let t = live.maxTempC {
                b += " · \(Format.celsius(t))"
                if live.batteryTempsC.count > 1 {
                    b += " (" + live.batteryTempsC.map { String(format: "%.1f", $0) }.joined(separator: "/") + ")"
                }
            }
            if !live.cellVoltages.isEmpty {
                b += " · Cells " + live.cellVoltages.map { String(format: "%.3f", $0) }.joined(separator: "/") + " V"
                if let d = live.cellImbalanceMV { b += " (Δ \(Int(d.rounded())) mV)" }
            }
            lines.append(("Battery", b))
        }

        if let b = s.battery {
            lines.append(("Capacity", "Rem \(Format.mAh(b.rawCurrentMAh)) · Full \(Format.mAh(b.fullChargeMAh)) · Nominal \(Format.mAh(b.nominalMAh)) · Design \(Format.mAh(b.designMAh))"))
            var h = "Apple \(Format.percent(s.apple?.maxCapacityPercent))"
            if s.apple == nil { h += profilerRequested ? " (system_profiler unavailable)" : " (skipped with --fast)" }
            h += " · Measured \(Format.percent(b.measuredHealthPercent)) · Nominal \(Format.percent(b.nominalHealthPercent))"
            h += " · Cycles \(b.cycleCount.map(String.init) ?? Format.dash)/\(b.designCycleCount.map(String.init) ?? Format.dash)"
            if let c = s.apple?.condition { h += " · \(Format.conditionText(c))" }
            lines.append(("Health", h))
            var m = "Gauge " + (b.deviceName ?? s.apple?.deviceName ?? Format.dash)
            if let vendor = b.manufacturerData?.cellVendor { m += " · Cell \(vendor)" }
            if let fw = s.apple?.firmwareVersion ?? b.manufacturerData?.firmwareVersionHex { m += " · FW \(fw)" }
            if let serial = b.serial { m += " · Serial \(serial)" }
            lines.append(("Chip", m))
        } else {
            lines.append(("Battery", "No battery detected"))
        }

        lines.append(contentsOf: chargerLines(s.charger, live: live))
        lines.append(contentsOf: powerOutLines(s.powerOut))

        let width = 9
        return lines.map { label, value in
            let pad = String(repeating: " ", count: max(0, width - label.count))
            return "\(label)\(pad)  \(value)"
        }.joined(separator: "\n")
    }

    static func powerLine(_ f: PowerFlow) -> String {
        switch f.state {
        case .charging:
            var s = "Charger \(Format.watts(f.adapterW)) → System \(Format.watts(f.systemW)) + Battery \(Format.watts(f.batteryW, signed: true))"
            if let o = f.otherW, o >= 1 { s += " (other loss \(Format.watts(o)))" }
            return s
        case .batteryAssist:
            return "System \(Format.watts(f.systemW)) = Charger \(Format.watts(f.adapterW)) + Battery Assist \(Format.watts(f.dischargeW))"
        case .acIdle:
            return "Charger \(Format.watts(f.adapterW)) → System \(Format.watts(f.systemW)) · Battery \(Format.watts(f.batteryW, signed: true))"
        case .onBattery:
            return "System \(Format.watts(f.systemW)) ← Battery \(Format.watts(f.batteryW, signed: true))"
        case .unknown:
            return "System \(Format.watts(f.systemW))"
        }
    }

    static func chargerLines(_ c: ChargerInfo, live: LiveSample?) -> [(String, String)] {
        guard c.connected else { return [("Charger", "Not Connected")] }
        var first = c.titleText
        if let m = c.manufacturer ?? c.vendorName, c.name != nil { first += " · \(m)" }
        if let w = c.ratedW { first += " · \(w) W rated" } else if let w = c.capabilityW { first += " · ~\(w) W max" }
        if let fam = c.familyName { first += " · \(fam)" }
        var lines = [("Charger", first)]

        var second = "Input \(Format.watts(live?.adapterW))"
        if let v = live?.adapterV, let a = live?.adapterA {
            var va = "\(Format.volts(v)) × \(Format.amps(a))"
            if let drop = c.voltageDropV(liveV: v), abs(drop) >= 0.05 {
                va += ", \(Format.volts(drop, signed: true))"
            }
            second += " (\(va))"
        }
        if let ct = c.contractText { second += " · Contract \(ct)" }
        if let port = c.portDisplayText {
            second += " · \(port)"
            if let cc = c.orientationText { second += " (\(cc))" }
        }
        lines.append(("", second))

        var thirdParts: [String] = []
        if let pmuW = c.powerDistribution?.inputPowerW {
            var pmu = "PMU \(Format.watts(pmuW))"
            if let pmuA = c.powerDistribution?.inputCurrentA { pmu += " (\(Format.amps(pmuA)))" }
            thirdParts.append(pmu)
        }
        if let rev = Format.pdRevision(c.pdSpecRevision) { thirdParts.append("PD \(rev)") }
        if let vid = c.vendorID {
            var id = "VID \(Format.hex16(vid))"
            if let vn = c.vendorName { id += " (\(vn))" }
            if let pid = c.productID { id += " PID \(Format.hex16(pid))" }
            thirdParts.append(id)
        }
        if let pType = c.partnerIdentity?.productTypeName { thirdParts.append(pType) }
        if !thirdParts.isEmpty { lines.append(("", thirdParts.joined(separator: " · "))) }

        var fourthParts: [String] = []
        if let t = live?.chargerTempC { fourthParts.append("Charger \(Format.celsius(t))") }
        if let bus = live?.mainBusVoltageV { fourthParts.append("PPBUS \(Format.volts(bus))") }
        if let tgtI = live?.chargerTargetCurrentA {
            var tgt = "Target \(Format.amps(tgtI))"
            if let tgtV = live?.chargerTargetCellVoltageV { tgt += " / \(Format.volts(tgtV, decimals: 3))/cell" }
            fourthParts.append(tgt)
        }
        if let modes = c.detectedSourceModesText { fourthParts.append("Sources \(modes)") }
        if !fourthParts.isEmpty { lines.append(("", fourthParts.joined(separator: " · "))) }

        if let cable = c.cableSummary {
            var cableLine = "Cable \(cable)"
            if let cvid = c.cableVendorID {
                cableLine += " · VID \(Format.hex16(cvid))"
                if let cvn = c.cableVendorName { cableLine += " (\(cvn))" }
                if let cpid = c.cableProductID { cableLine += " PID \(Format.hex16(cpid))" }
            }
            lines.append(("", cableLine))
        }
        if let p = c.profilesText { lines.append(("", "Profiles \(p)")) }
        return lines
    }

    static func powerOutLines(_ ports: [PowerOutPortInfo]) -> [(String, String)] {
        guard !ports.isEmpty else { return [] }
        var lines: [(String, String)] = []
        for (idx, p) in ports.enumerated() {
            let label = idx == 0 ? "Power Out" : ""
            var firstParts: [String] = []
            var portTag = p.portName
            if let cc = p.orientationText { portTag += " (\(cc))" }
            firstParts.append(portTag)
            firstParts.append(p.titleText)
            if let w = p.livePowerW {
                var liveStr = Format.watts(w)
                if let v = p.liveVoltageV, let a = p.liveCurrentA {
                    liveStr += " (\(Format.volts(v)) × \(Format.amps(a)))"
                }
                firstParts.append(liveStr)
            }
            if let neg = p.negotiatedContractText {
                firstParts.append("Negotiated \(neg)")
            }
            lines.append((label, firstParts.joined(separator: " · ")))

            var secondParts: [String] = []
            if let role = p.roleSummary { secondParts.append(role) }
            if let rev = Format.pdRevision(p.pdSpecRevision) { secondParts.append("PD \(rev)") }
            if let vid = p.vendorID {
                var id = "VID \(Format.hex16(vid))"
                if let vn = p.vendorName { id += " (\(vn))" }
                if let pid = p.productID { id += " PID \(Format.hex16(pid))" }
                secondParts.append(id)
            }
            if let spd = p.usbSpeed { secondParts.append(spd) }
            if let vconnMA = p.vconnCurrentMA, vconnMA > 0 {
                secondParts.append("VCONN \(vconnMA) mA")
            }
            if !secondParts.isEmpty { lines.append(("", secondParts.joined(separator: " · "))) }

            if let cable = p.cableSummary {
                var cableStr = "Cable \(cable)"
                if let cvid = p.cableVendorID {
                    cableStr += " · VID \(Format.hex16(cvid))"
                    if let cvn = p.cableVendorName { cableStr += " (\(cvn))" }
                    if let cpid = p.cableProductID { cableStr += " PID \(Format.hex16(cpid))" }
                }
                if p.hasSOPDoublePrime { cableStr += " · SOP''" }
                lines.append(("", cableStr))
            } else if p.vconnActive == true {
                lines.append(("", "Cable No eMarker detected (standard 3A / USB 2.0 cable)"))
            }
        }
        return lines
    }

    static let watchHeader = "Time      System    Charger   Battery    Status                         Charge  Temp"

    static func watchLine(_ s: Snapshot) -> String {
        let time = Format.clock(s.time)
        func col(_ text: String, _ width: Int) -> String {
            let visible = text.reduce(0) { $0 + ($1.unicodeScalars.first!.value > 0x2E80 ? 2 : 1) }
            return text + String(repeating: " ", count: max(1, width - visible))
        }
        let f = s.flow
        return col(time, 10)
            + col(Format.watts(f.systemW), 10)
            + col(Format.watts(f.adapterW), 10)
            + col(Format.watts(f.batteryW, signed: true), 11)
            + col(Format.stateText(f.state), 31)
            + col(Format.percent(s.displayPercent), 8)
            + Format.celsius(s.live?.maxTempC)
            + (s.live?.isLive == false ? "  (slow)" : "")
    }
}
