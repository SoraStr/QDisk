import XCTest
@testable import SMARTCore

final class SMARTServiceTests: XCTestCase {

    private var savedLanguage: L10n.Language = .en

    override func setUp() {
        super.setUp()
        savedLanguage = L10n.current
        L10n.setLanguage(.en)  // Tests expect English strings
    }

    override func tearDown() {
        L10n.setLanguage(savedLanguage)
        super.tearDown()
    }

    // MARK: - Basic existence

    func testSMARTServiceCanBeCreated() {
        let service = SMARTService()
        XCTAssertNotNil(service)
    }

    // MARK: - ATA SMART attribute parsing

    /// Build a valid 512-byte ATA SMART READ DATA response with one
    /// attribute entry (ID 5, "Reallocated Sectors Count") and
    /// verify the parser extracts it correctly.
    func testATAParseSMARTAttributes_singleEntry() {
        var data = Data(count: 512)

        // Byte 0–1: SMART revision (unused by parser).
        data[0] = 0x01
        data[1] = 0x00

        // --- Attribute 0 at offset 2 ---
        // ID = 5
        data[2] = 5
        // Flags = 0x000F (bit 0 = pre-failure, bit 1 = online, bit 2 = performance)
        data[3] = 0x0F
        data[4] = 0x00
        // Current = 100
        data[5] = 100
        // Worst = 98
        data[6] = 98
        // Raw value = 3 (6 bytes, LE)
        data[7]  = 3
        data[8]  = 0
        data[9]  = 0
        data[10] = 0
        data[11] = 0
        data[12] = 0
        // Reserved byte at offset 13
        data[13] = 0

        // --- Remaining 29 attribute slots (offsets 14–361) left as zero → skipped.

        // --- Threshold table at offset 362 ---
        // Threshold for attribute 0 (ID 5) = 36
        data[362] = 36
        // Remaining thresholds left at 0.

        // --- Checksum (byte 511) ---
        data[511] = 0

        let attributes = ATACommand.parseSMARTAttributes(data)

        XCTAssertEqual(attributes.count, 1, "Should find exactly 1 attribute")

        let attr = attributes[0]
        XCTAssertEqual(attr.id, 5)
        XCTAssertEqual(attr.name, "Reallocated Sectors Count")
        XCTAssertEqual(attr.current, 100)
        XCTAssertEqual(attr.worst, 98)
        XCTAssertEqual(attr.threshold, 36)
        XCTAssertEqual(attr.rawValue, 3)
        // Threshold 36 → current 100 is well above → .good
        XCTAssertEqual(attr.status, .good)
    }

    /// Verify that entries with id == 0 are correctly skipped.
    func testATAParseSMARTAttributes_skipsZeroID() {
        var data = Data(count: 512)

        // First entry: ID = 0 (should be skipped).
        data[2] = 0
        data[5] = 100
        data[6] = 100

        // Second entry at offset 14: ID = 9 (Power-On Hours).
        data[14] = 9
        data[15] = 0x0B // flags low
        data[16] = 0x00 // flags high
        data[17] = 90   // current
        data[18] = 90   // worst
        data[19] = 0xFF // raw byte 0
        data[20] = 0xFF // raw byte 1
        data[21] = 0x00
        data[22] = 0x00
        data[23] = 0x00
        data[24] = 0x00
        data[25] = 0x00 // reserved
        // Threshold for attr 1 (index 1 → offset 363) = 0
        data[363] = 0

        data[511] = 0

        let attributes = ATACommand.parseSMARTAttributes(data)

        XCTAssertEqual(attributes.count, 1, "Zero-ID entry should be skipped")
        XCTAssertEqual(attributes[0].id, 9)
        XCTAssertEqual(attributes[0].name, "Power-On Hours")
        XCTAssertEqual(attributes[0].current, 90)
        XCTAssertEqual(attributes[0].rawValue, 0xFFFF)
    }

    /// Verify that too-short data returns an empty array.
    func testATAParseSMARTAttributes_tooShortData() {
        let data = Data(count: 256)
        let attributes = ATACommand.parseSMARTAttributes(data)
        XCTAssertTrue(attributes.isEmpty)
    }

    // MARK: - ATA IDENTIFY DEVICE parsing

    func testATAParseIdentifyData_valid() {
        var data = Data(count: 512)

        // Helper: write a big-endian-swapped ASCII string into ATA words.
        func writeATAString(_ string: String, startWord: Int) {
            let ascii = string.utf8.map { $0 }
            for (i, ch) in ascii.enumerated() {
                let byteOffset = startWord * 2 + i
                guard byteOffset < data.count else { break }
                // Swap within each word: even byte → odd position, odd → even.
                let isLowByte = (i % 2 == 0)
                if isLowByte {
                    data[byteOffset + 1] = ch  // high byte of word
                } else {
                    data[byteOffset - 1] = ch  // low byte of word
                }
            }
        }

        // Model: words 27–46  (offset 54)
        writeATAString("Samsung SSD 840 EVO   ", startWord: 27)
        // Serial: words 10–19 (offset 20)
        writeATAString("S1DBNSAF123456W", startWord: 10)

        guard let result = ATACommand.parseIdentifyData(data) else {
            XCTFail("parseIdentifyData returned nil for valid data")
            return
        }

        XCTAssertEqual(result.model, "Samsung SSD 840 EVO")
        XCTAssertEqual(result.serial, "S1DBNSAF123456W")
    }

    func testATAParseIdentifyData_tooShortData() {
        let data = Data(count: 50)
        XCTAssertNil(ATACommand.parseIdentifyData(data))
    }

    // MARK: - NVMe SMART log page parsing

    /// Build a valid 512-byte NVMe SMART / Health Information Log and
    /// verify every extracted field.
    func testNVMEParseSMARTLogPage_valid() {
        var data = Data(count: 512)

        // Critical Warning (byte 0): bit 0 = spare below threshold.
        data[0] = 0x01

        // Temperature (bytes 1–2): 313 K → 40 C.
        data[1] = 0x39   // low byte: 0x39
        data[2] = 0x01   // high byte: 0x01 → 0x0139 = 313

        // Available Spare (byte 3): 90 %
        data[3] = 90

        // Available Spare Threshold (byte 4): 10 %
        data[4] = 10

        // Percentage Used (byte 5): 5 %
        data[5] = 5

        // --- 8-byte LE fields ---
        func writeLE64(_ offset: Int, _ value: UInt64) {
            var v = value
            for i in 0 ..< 8 {
                data[offset + i] = UInt8(v & 0xFF)
                v >>= 8
            }
        }

        writeLE64(32,  10_000_000)  // Data Units Read
        writeLE64(48,   5_000_000)  // Data Units Written
        writeLE64(64,  50_000_000)  // Host Read Commands
        writeLE64(80,  30_000_000)  // Host Write Commands
        writeLE64(96,       1_200)  // Controller Busy Time (minutes)
        writeLE64(112,        500)  // Power Cycles
        writeLE64(128,      8_000)  // Power On Hours
        writeLE64(144,         12)  // Unsafe Shutdowns
        writeLE64(160,          0)  // Media Errors
        writeLE64(176,          3)  // Error Log Entries

        let attributes = NVMeCommand.parseSMARTLogPage(data)

        // We expect 14 attributes.
        XCTAssertEqual(attributes.count, 14)

        // Build a lookup dictionary by ID for easy verification.
        let lookup = Dictionary(uniqueKeysWithValues: attributes.map { ($0.id, $0) })

        XCTAssertEqual(lookup[200]?.rawValue, 1,         "Critical Warning")
        XCTAssertEqual(lookup[200]?.name, "Critical Warning")

        XCTAssertEqual(lookup[201]?.rawValue, 40,        "Temperature (Celsius)")
        XCTAssertEqual(lookup[201]?.name, "Temperature")

        XCTAssertEqual(lookup[202]?.rawValue, 90,        "Available Spare")
        XCTAssertEqual(lookup[204]?.rawValue, 5,         "Percentage Used")

        XCTAssertEqual(lookup[205]?.rawValue, 10_000_000, "Data Units Read")
        XCTAssertEqual(lookup[206]?.rawValue,  5_000_000, "Data Units Written")
        XCTAssertEqual(lookup[207]?.rawValue, 50_000_000, "Host Read Commands")
        XCTAssertEqual(lookup[208]?.rawValue, 30_000_000, "Host Write Commands")
        XCTAssertEqual(lookup[209]?.rawValue,      1_200, "Controller Busy Time")
        XCTAssertEqual(lookup[210]?.rawValue,        500, "Power Cycles")
        XCTAssertEqual(lookup[211]?.rawValue,      8_000, "Power On Hours")
        XCTAssertEqual(lookup[212]?.rawValue,         12, "Unsafe Shutdowns")
        XCTAssertEqual(lookup[213]?.rawValue,          0, "Media Errors")
        XCTAssertEqual(lookup[214]?.rawValue,          3, "Error Log Entries")
    }

    /// NVMe temperature below 274 K should yield 0 C (not negative).
    func testNVMEParseSMARTLogPage_lowTemperature() {
        var data = Data(count: 512)
        data[1] = 0x0A   // 0x010A = 266 K
        data[2] = 0x01

        let attributes = NVMeCommand.parseSMARTLogPage(data)
        let tempAttr = attributes.first { $0.id == 201 }
        XCTAssertEqual(tempAttr?.rawValue, 0, "Temperature below 273 K should clamp to 0 C")
    }

    func testNVMEParseSMARTLogPage_tooShortData() {
        let data = Data(count: 256)
        let attributes = NVMeCommand.parseSMARTLogPage(data)
        XCTAssertTrue(attributes.isEmpty)
    }
}
