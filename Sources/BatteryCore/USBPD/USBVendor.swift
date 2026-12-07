import Foundation

public enum USBVendor {
    /// Number of official USB-IF vendor entries compiled into `USBVendorDatabase`.
    public static var databaseCount: Int { USBVendorDatabase.count }

    /// Concise display name for a 16-bit USB-IF Vendor ID:
    /// prefers curated brand names for common charger, dock, cable, and PD-silicon vendors,
    /// falling back to the official USB-IF vendor list with legal suffixes trimmed.
    public static func name(_ id: Int) -> String? {
        if let short = shortBrandName(id) {
            return short
        }
        guard let registered = registeredName(id) else { return nil }
        return conciseCompanyName(registered)
    }

    /// Exact company name as registered in the official USB-IF vendor list (`usbif.json`).
    public static func registeredName(_ id: Int) -> String? {
        guard (1...0xFFFF).contains(id) else { return nil }
        let target = UInt16(id)
        return USBVendorDatabase.packedEntries.withUTF8Buffer { buf in
            var lo = 0
            var hi = buf.count
            while lo < hi {
                let mid = lo + (hi - lo) / 2
                var lineStart = mid
                while lineStart > lo, buf[lineStart - 1] != 0x0A {
                    lineStart -= 1
                }
                var lineEnd = mid
                while lineEnd < hi, buf[lineEnd] != 0x0A {
                    lineEnd += 1
                }
                guard lineEnd - lineStart >= 6,
                      buf[lineStart + 4] == 0x09,
                      let vid = parseHex16(buf, at: lineStart) else {
                    return nil
                }
                if vid == target {
                    return String(decoding: buf[(lineStart + 5)..<lineEnd], as: UTF8.self)
                } else if vid < target {
                    lo = min(lineEnd + 1, hi)
                } else {
                    hi = lineStart
                }
            }
            return nil
        }
    }

    /// Verified concise brand names for common charger, smartphone, cable, dock, display, and USB-PD IC makers.
    private static func shortBrandName(_ id: Int) -> String? {
        switch id {
        case 0x03F0: return "HP"
        case 0x040B: return "Weltrend"
        case 0x0424: return "Microchip"
        case 0x043E: return "LG"
        case 0x0451: return "Texas Instruments"
        case 0x045E: return "Microsoft"
        case 0x047D: return "Kensington"
        case 0x0483: return "STMicroelectronics"
        case 0x0489: return "Foxconn"
        case 0x04A5: return "BenQ"
        case 0x04B4, 0x058B: return "Infineon"
        case 0x04CA: return "Lite-On"
        case 0x04E8: return "Samsung"
        case 0x04F2: return "Chicony"
        case 0x0502: return "Acer"
        case 0x050D: return "Belkin"
        case 0x054C: return "Sony"
        case 0x056D: return "EIZO"
        case 0x057E: return "Nintendo"
        case 0x05AC: return "Apple"
        case 0x05C6: return "Qualcomm"
        case 0x05DD: return "Delta"
        case 0x05E3: return "Genesys Logic"
        case 0x0B05: return "ASUS"
        case 0x0BB4: return "HTC"
        case 0x0BDA: return "Realtek"
        case 0x0E8D: return "MediaTek"
        case 0x1048: return "Targus"
        case 0x12D1: return "Huawei"
        case 0x14B0: return "StarTech"
        case 0x1532: return "Razer"
        case 0x17E9: return "DisplayLink"
        case 0x17EF: return "Lenovo"
        case 0x18D1: return "Google"
        case 0x19D2: return "ZTE"
        case 0x1A86: return "WCH"
        case 0x1ACB: return "Salcomp"
        case 0x1B1C: return "Corsair"
        case 0x1C7B, 0x208E: return "Luxshare"
        case 0x1D5C: return "Fresco Logic"
        case 0x1DA0: return "Parade"
        case 0x1E91: return "OWC"
        case 0x1FC9: return "NXP"
        case 0x2109: return "VIA Labs"
        case 0x2188: return "CalDigit"
        case 0x2230: return "Plugable"
        case 0x22D9: return "OPPO"
        case 0x2717: return "Xiaomi"
        case 0x28DE: return "Valve"
        case 0x291A: return "Anker"
        case 0x29CF: return "Richtek"
        case 0x2A45: return "Meizu"
        case 0x2A70: return "OnePlus"
        case 0x2A8C: return "Sonnet"
        case 0x2B01: return "ZMI"
        case 0x2B89: return "UGREEN"
        case 0x2BD5: return "Cable Matters"
        case 0x2CA3: return "DJI"
        case 0x2D79: return "LDR"
        case 0x2D95: return "vivo"
        case 0x2D9F: return "Sabrent"
        case 0x2DC0: return "Chipsea"
        case 0x2DE5: return "j5create"
        case 0x2E87: return "Injoinic"
        case 0x2E99: return "Hynetek"
        case 0x2EC3: return "Huntkey"
        case 0x2F49: return "Aukey"
        case 0x310E: return "Satechi"
        case 0x311C: return "Southchip"
        case 0x3126: return "Momax"
        case 0x315B: return "Baseus"
        case 0x32AC: return "Framework"
        case 0x339B: return "Honor"
        case 0x34BD: return "ORICO"
        case 0x34F4: return "Joulwatt"
        case 0x3746: return "EcoFlow"
        case 0x37A0: return "NuVolta"
        case 0x3979: return "Torras"
        case 0x413C: return "Dell"
        case 0x8086, 0x8087: return "Intel"
        default: return nil
        }
    }

    private static let corporateSuffixes: [String] = [
        "- obsolete",
        "co., ltd.", "co., ltd", "co.,ltd.", "co.,ltd", "co. ltd.", "co. ltd", "co., inc.",
        "corp., ltd.", "corp., ltd",
        "gmbh & co. kg", "gmbh",
        "pte. ltd.", "pte ltd.", "pte ltd",
        "incorporated", "inc.", "inc",
        "corporation", "corp.", "corp",
        "limited", "ltd.", "ltd",
        "l.l.c.", "llc",
        "s.r.l.", "s.a.", "b.v.", "a/s", "plc", "asa", "ag", "ab",
    ]

    static func conciseCompanyName(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var changed = true
        while changed {
            changed = false
            let lower = s.lowercased()
            for suffix in corporateSuffixes {
                guard lower.hasSuffix(suffix) else { continue }
                let cutIndex = s.index(s.endIndex, offsetBy: -suffix.count)
                // Require a word/punctuation boundary before the suffix.
                if cutIndex > s.startIndex {
                    let prev = s[s.index(before: cutIndex)]
                    guard prev == " " || prev == "," || prev == "." || prev == ")" else { continue }
                }
                let candidate = s[..<cutIndex]
                    .trimmingCharacters(in: CharacterSet(charactersIn: " ,.-"))
                if candidate.count >= 2 {
                    s = String(candidate)
                    changed = true
                    break
                }
            }
        }
        return s
    }

    @inline(__always)
    private static func parseHex16(_ buf: UnsafeBufferPointer<UInt8>, at offset: Int) -> UInt16? {
        var acc: UInt16 = 0
        for i in 0..<4 {
            let b = buf[offset + i]
            let nibble: UInt16
            if b >= 0x30 && b <= 0x39 {
                nibble = UInt16(b - 0x30)
            } else if b >= 0x41 && b <= 0x46 {
                nibble = UInt16(b - 0x41 + 10)
            } else if b >= 0x61 && b <= 0x66 {
                nibble = UInt16(b - 0x61 + 10)
            } else {
                return nil
            }
            acc = (acc << 4) | nibble
        }
        return acc
    }
}
