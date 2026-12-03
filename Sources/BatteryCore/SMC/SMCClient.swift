import Foundation
import IOKit

/// Read-only client for the AppleSMC user client. No root needed for reads.
///
/// Uses the classic 80-byte `SMCKeyData_t` exchange through selector 2 (`kSMCHandleYPCEvent`).
/// The struct is assembled byte-wise at fixed offsets so Swift layout never matters:
/// key @0, keyInfo.dataSize @28, keyInfo.dataType @32, result @40, data8 (command) @42,
/// data32 @44, bytes[32] @48.
///
/// Not thread-safe: create and use it from one thread (the main actor in the app).
public final class SMCClient {
    private struct KeyInfo {
        let size: UInt32
        let type: UInt32
    }

    private enum Offset {
        static let key = 0
        static let dataSize = 28
        static let dataType = 32
        static let result = 40
        static let command = 42
        static let data32 = 44
        static let bytes = 48
    }

    private enum Command: UInt8 {
        case readKey = 5
        case keyFromIndex = 8
        case keyInfo = 9
    }

    private static let structSize = 80
    private static let handleYPCEvent: UInt32 = 2

    private var connection: io_connect_t = 0
    private var infoCache: [UInt32: KeyInfo] = [:]
    private var missingKeys: Set<UInt32> = []

    public init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var conn: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &conn) == KERN_SUCCESS else { return nil }
        connection = conn
    }

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    /// Reads one key; nil when the key does not exist on this machine or the read fails.
    public func read(_ key: String) -> SMCValue? {
        guard let code = Self.fourCC(key) else { return nil }
        guard let info = keyInfo(code) else { return nil }
        var input = [UInt8](repeating: 0, count: Self.structSize)
        Self.put(&input, Offset.key, code)
        Self.put(&input, Offset.dataSize, info.size)
        input[Offset.command] = Command.readKey.rawValue
        guard let out = call(&input), out[Offset.result] == 0 else { return nil }
        let size = Int(min(info.size, 32))
        return SMCValue(key: key, type: Self.string(info.type),
                        bytes: Array(out[Offset.bytes..<(Offset.bytes + size)]))
    }

    public func double(_ key: String) -> Double? {
        read(key)?.doubleValue()
    }

    /// All key names, for diagnostics.
    public func allKeys() -> [String] {
        guard let countValue = read("#KEY"), countValue.bytes.count >= 4 else { return [] }
        // '#KEY' is big-endian even on Apple Silicon; cap defensively against corrupt reads.
        let rawCount = countValue.bytes.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let count = min(rawCount, 10_000)
        var keys: [String] = []
        for i in 0..<count {
            var input = [UInt8](repeating: 0, count: Self.structSize)
            input[Offset.command] = Command.keyFromIndex.rawValue
            Self.put(&input, Offset.data32, i)
            guard let out = call(&input), out[Offset.result] == 0 else { continue }
            keys.append(Self.string(Self.get(out, Offset.key)))
        }
        return keys
    }

    private func keyInfo(_ code: UInt32) -> KeyInfo? {
        if let cached = infoCache[code] { return cached }
        if missingKeys.contains(code) { return nil }
        var input = [UInt8](repeating: 0, count: Self.structSize)
        Self.put(&input, Offset.key, code)
        input[Offset.command] = Command.keyInfo.rawValue
        guard let out = call(&input), out[Offset.result] == 0 else {
            missingKeys.insert(code)
            return nil
        }
        let info = KeyInfo(size: Self.get(out, Offset.dataSize), type: Self.get(out, Offset.dataType))
        guard info.size > 0 else {
            missingKeys.insert(code)
            return nil
        }
        infoCache[code] = info
        return info
    }

    private func call(_ input: inout [UInt8]) -> [UInt8]? {
        guard connection != 0 else { return nil }
        var output = [UInt8](repeating: 0, count: Self.structSize)
        var outputSize = Self.structSize
        let kr = IOConnectCallStructMethod(connection, Self.handleYPCEvent,
                                           &input, Self.structSize, &output, &outputSize)
        return kr == KERN_SUCCESS ? output : nil
    }

    // MARK: - Byte helpers (struct fields are native-endian UInt32)

    static func fourCC(_ key: String) -> UInt32? {
        let utf8 = Array(key.utf8)
        guard utf8.count == 4 else { return nil }
        return utf8.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    static func string(_ code: UInt32) -> String {
        let bytes = [UInt8((code >> 24) & 0xFF), UInt8((code >> 16) & 0xFF), UInt8((code >> 8) & 0xFF), UInt8(code & 0xFF)]
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func put(_ buffer: inout [UInt8], _ offset: Int, _ value: UInt32) {
        withUnsafeBytes(of: value) { raw in
            for i in 0..<4 { buffer[offset + i] = raw[i] }
        }
    }

    private static func get(_ buffer: [UInt8], _ offset: Int) -> UInt32 {
        Array(buffer[offset..<(offset + 4)]).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
    }
}
