import XCTest
@testable import SMARTCore

final class DiskInfoTests: XCTestCase {

    // MARK: - DiskInfo initialization

    func testDiskInfoInitialization_allFields() {
        let attributes: [SMARTAttribute] = [
            SMARTAttribute(id: 5, name: "Reallocated Sectors Count", current: 100, worst: 100, threshold: 36, rawValue: 0),
            SMARTAttribute(id: 9, name: "Power-On Hours", current: 90, worst: 90, threshold: 0, rawValue: 12_345)
        ]

        let disk = DiskInfo(
            bsdName: "disk0",
            model: "APPLE SSD SM0512L",
            serial: "S3Z2NY0M123456",
            capacity: 500_277_790_720,
            deviceProtocol: "SATA",
            isInternal: true,
            smartCapable: true,
            smartStatus: .passed,
            attributes: attributes
        )

        XCTAssertEqual(disk.bsdName, "disk0")
        XCTAssertEqual(disk.id, "disk0")
        XCTAssertEqual(disk.model, "APPLE SSD SM0512L")
        XCTAssertEqual(disk.serial, "S3Z2NY0M123456")
        XCTAssertEqual(disk.capacity, 500_277_790_720)
        XCTAssertEqual(disk.deviceProtocol, "SATA")
        XCTAssertTrue(disk.isInternal)
        XCTAssertTrue(disk.smartCapable)
        XCTAssertEqual(disk.smartStatus, .passed)
        XCTAssertEqual(disk.attributes.count, 2)
        XCTAssertEqual(disk.attributes[0].name, "Reallocated Sectors Count")
    }

    // MARK: - SMARTStatus.fromString()

    func testSMARTStatus_fromString_verified() {
        XCTAssertEqual(SMARTStatus.fromString("Verified"), .passed)
    }

    func testSMARTStatus_fromString_passed() {
        XCTAssertEqual(SMARTStatus.fromString("Passed"), .passed)
    }

    func testSMARTStatus_fromString_failing() {
        XCTAssertEqual(SMARTStatus.fromString("Failing"), .failing)
    }

    func testSMARTStatus_fromString_unknown() {
        XCTAssertEqual(SMARTStatus.fromString("SomethingElse"), .unknown)
    }

    func testSMARTStatus_fromString_unsupported() {
        XCTAssertEqual(SMARTStatus.fromString("Not Supported"), .unsupported)
    }

    // MARK: - Formatted capacity

    func testFormattedCapacity_tb() {
        let disk = DiskInfo(
            bsdName: "disk1",
            capacity: 2_000_000_000_000  // 2 TB
        )
        XCTAssertEqual(disk.formattedCapacity, "2.0 TB")
    }

    func testFormattedCapacity_gb() {
        let disk = DiskInfo(
            bsdName: "disk2",
            capacity: 500_000_000_000   // 500 GB
        )
        XCTAssertEqual(disk.formattedCapacity, "500.0 GB")
    }

    func testFormattedCapacity_mb() {
        let disk = DiskInfo(
            bsdName: "disk3",
            capacity: 256_000_000       // 256 MB
        )
        XCTAssertEqual(disk.formattedCapacity, "256.0 MB")
    }

    func testFormattedCapacity_kb() {
        let disk = DiskInfo(
            bsdName: "disk4",
            capacity: 1_500             // 1.5 KB
        )
        XCTAssertEqual(disk.formattedCapacity, "1.5 KB")
    }

    func testFormattedCapacity_bytes() {
        let disk = DiskInfo(
            bsdName: "disk5",
            capacity: 512                // 512 B
        )
        XCTAssertEqual(disk.formattedCapacity, "512 B")
    }
}
