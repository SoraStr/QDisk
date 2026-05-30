import XCTest
@testable import SMARTCore

final class SMARTAttributeTests: XCTestCase {

    // MARK: - Attribute name lookup

    func testKnownAttributeNames() {
        XCTAssertEqual(SMARTAttributeNames.name(for: 5), "Reallocated Sectors Count")
        XCTAssertEqual(SMARTAttributeNames.name(for: 194), "Temperature Celsius")
    }

    func testUnknownAttributeReturnsFormattedString() {
        XCTAssertEqual(SMARTAttributeNames.name(for: 99), "Unknown (ID: 99)")
        XCTAssertEqual(SMARTAttributeNames.name(for: 0), "Unknown (ID: 0)")
        XCTAssertEqual(SMARTAttributeNames.name(for: 159), "Unknown (ID: 159)")
    }

    // MARK: - AttrStatus evaluation

    func testAttrStatusEvaluate() {
        // Good: well above threshold
        XCTAssertEqual(
            AttrStatus.evaluate(current: 200, worst: 180, threshold: 50),
            .good
        )

        // Warning: close to threshold but not yet crossed
        XCTAssertEqual(
            AttrStatus.evaluate(current: 55, worst: 50, threshold: 50),
            .warning
        )

        // Critical: at or below threshold
        XCTAssertEqual(
            AttrStatus.evaluate(current: 50, worst: 50, threshold: 50),
            .critical
        )
        XCTAssertEqual(
            AttrStatus.evaluate(current: 30, worst: 20, threshold: 50),
            .critical
        )

        // Unknown: threshold is 0 (undefined)
        XCTAssertEqual(
            AttrStatus.evaluate(current: 100, worst: 100, threshold: 0),
            .unknown
        )
    }

    // MARK: - SMARTAttribute equality

    func testSMARTAttributeEquality() {
        let a = SMARTAttribute(
            id: 5,
            name: SMARTAttributeNames.name(for: 5),
            current: 100,
            worst: 90,
            threshold: 50,
            rawValue: 0
        )
        let b = SMARTAttribute(
            id: 5,
            name: SMARTAttributeNames.name(for: 5),
            current: 100,
            worst: 90,
            threshold: 50,
            rawValue: 0
        )
        let c = SMARTAttribute(
            id: 5,
            name: SMARTAttributeNames.name(for: 5),
            current: 100,
            worst: 90,
            threshold: 50,
            rawValue: 1
        )

        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    // MARK: - rawValueHex formatting

    func testRawValueHexFormatting() {
        let attr = SMARTAttribute(
            id: 194,
            name: SMARTAttributeNames.name(for: 194),
            current: 100,
            worst: 80,
            threshold: 0,
            rawValue: 0x2B
        )
        // Format is 16-char zero-padded hex (UInt64 → "%016llX")
        XCTAssertEqual(attr.rawValueHex, "000000000000002B")

        let zero = SMARTAttribute(
            id: 1,
            name: SMARTAttributeNames.name(for: 1),
            current: 200,
            worst: 200,
            threshold: 30,
            rawValue: 0
        )
        XCTAssertEqual(zero.rawValueHex, "0000000000000000")
    }
}
