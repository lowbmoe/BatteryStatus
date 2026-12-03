import Testing
@testable import BatteryCore

/// Byte patterns are real reads from this Mac's SMC (see design notes).
struct SMCValueTests {
    @Test func unsignedSixteenLittleEndian() {
        // B0AV: battery voltage 12425 mV
        #expect(SMCDecoder.decode(type: "ui16", bytes: [0x89, 0x30], byteOrder: .little) == 12425)
    }

    @Test func signedSixteenLittleEndian() {
        // B0AC: battery current −1260 mA while discharging
        #expect(SMCDecoder.decode(type: "si16", bytes: [0x14, 0xFB], byteOrder: .little) == -1260)
    }

    @Test func signedThirtyTwoLittleEndian() {
        // B0AP: battery power −15655 mW
        #expect(SMCDecoder.decode(type: "si32", bytes: [0xD9, 0xC2, 0xFF, 0xFF], byteOrder: .little) == -15655)
    }

    @Test func unsignedThirtyTwoBigEndian() {
        // '#KEY' key count is big-endian even on Apple Silicon
        #expect(SMCDecoder.decode(type: "ui32", bytes: [0x00, 0x00, 0x08, 0x85], byteOrder: .big) == 2181)
    }

    @Test func floatLittleEndian() throws {
        // B1TI: 10.0
        #expect(SMCDecoder.decode(type: "flt ", bytes: [0x00, 0x00, 0x20, 0x41], byteOrder: .little) == 10.0)
        let v = try #require(SMCDecoder.decode(type: "flt ", bytes: [0x66, 0x66, 0xE6, 0x3E], byteOrder: .little))
        #expect(abs(v - 0.45) < 0.0001)
    }

    @Test func singleByteTypes() {
        #expect(SMCDecoder.decode(type: "ui8 ", bytes: [0x60], byteOrder: .little) == 96)
        #expect(SMCDecoder.decode(type: "si8 ", bytes: [0xFF], byteOrder: .little) == -1)
        #expect(SMCDecoder.decode(type: "flag", bytes: [0x01], byteOrder: .little) == 1)
    }

    @Test func intelFixedPointTypes() {
        #expect(SMCDecoder.decode(type: "sp78", bytes: [0x1E, 0x80], byteOrder: .little) == 30.5)
        #expect(SMCDecoder.decode(type: "fpe2", bytes: [0x00, 0x0A], byteOrder: .little) == 2.5)
    }

    @Test func shortPayloadAndUnknownTypeGiveNil() {
        #expect(SMCDecoder.decode(type: "ui16", bytes: [0x01], byteOrder: .little) == nil)
        #expect(SMCDecoder.decode(type: "flt ", bytes: [0, 0], byteOrder: .little) == nil)
        #expect(SMCDecoder.decode(type: "hex_", bytes: [0x01, 0x02], byteOrder: .little) == nil)
    }

    @Test func fourCCRoundTrip() {
        let code = SMCClient.fourCC("PSTR")
        #expect(code == 0x5053_5452)
        #expect(SMCClient.string(0x5053_5452) == "PSTR")
        #expect(SMCClient.fourCC("TOOLONG") == nil)
    }
}
