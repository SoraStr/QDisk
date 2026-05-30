# QDisk SMART Tool Implementation Plan

> **For implementer:** Use TDD throughout. Write failing test first. Watch it fail. Then implement.

**Goal:** Build a native macOS SwiftUI app that reads and displays hard drive SMART information (full attribute table) for SATA and NVMe drives via IOKit.

**Architecture:** Two-module SPM package — `SMARTCore` (IOKit data layer, data models, parsing) and `QDiskApp` (SwiftUI views, ViewModel). Device discovery via `IOServiceGetMatchingServices` matching `IOBlockStorageDevice`, SMART data via `IOConnectCallStructMethod` with ATA pass-through (SATA) and NVMe GetLogPage (NVMe), fallback to `IORegistryEntryCreateCFProperties` for basic status.

**Tech Stack:** Swift 5.9+, SwiftUI, IOKit, DiskArbitration, macOS 14+ target, SPM

---

## Project Structure

```
QDisk/
├── Package.swift
├── Sources/
│   ├── SMARTCore/
│   │   ├── Models/
│   │   │   ├── DiskInfo.swift
│   │   │   └── SMARTAttribute.swift
│   │   ├── SMARTService.swift
│   │   ├── ATACommand.swift
│   │   └── NVMeCommand.swift
│   └── QDiskApp/
│       ├── QDiskApp.swift
│       ├── ViewModel/
│       │   └── SMARTViewModel.swift
│       └── Views/
│           ├── ContentView.swift
│           ├── DiskListView.swift
│           ├── DiskDetailView.swift
│           ├── HealthOverviewView.swift
│           └── SMARTAttributeTable.swift
├── Tests/
│   ├── SMARTCoreTests/
│   │   ├── DiskInfoTests.swift
│   │   ├── SMARTAttributeTests.swift
│   │   └── SMARTServiceTests.swift
│   └── QDiskAppTests/
│       └── SMARTViewModelTests.swift
├── docs/plans/2026-05-29-smart-tool.md
├── DiskArbitration-API-Summary.md
├── IOKit-API-Summary.md
└── graphify-out/
```

---

## Task 1: Package.swift — Project Setup

**Files:**
- Create: `Package.swift`

**Step 1: Create Package.swift**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "QDisk",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SMARTCore"),
        .testTarget(
            name: "SMARTCoreTests",
            dependencies: ["SMARTCore"]
        ),
    ]
)
```

> **Note:** `QDiskApp` target will be added in Task 7 after models and service layer are built.

**Step 2: Verify package resolves**

Command: `cd /Users/hexiguan/Project/QDisk && swift package resolve`
Expected: Package resolved successfully.

---

## Task 2: Data Models — DiskInfo

**Files:**
- Create: `Sources/SMARTCore/Models/SMARTStatus.swift`
- Create: `Sources/SMARTCore/Models/SMARTAttribute.swift`
- Create: `Sources/SMARTCore/Models/DiskInfo.swift`
- Create: `Tests/SMARTCoreTests/DiskInfoTests.swift`

**Step 1: Write failing test**

```swift
// Tests/SMARTCoreTests/DiskInfoTests.swift
import XCTest
@testable import SMARTCore

final class DiskInfoTests: XCTestCase {

    func testDiskInfoInitialization() {
        let disk = DiskInfo(
            bsdName: "disk0",
            model: "APPLE SSD SM0512L",
            serial: "S29CNYAG123456",
            capacity: 500277790720,
            deviceProtocol: "NVMe",
            isInternal: true,
            smartCapable: true,
            smartStatus: .passed,
            attributes: []
        )

        XCTAssertEqual(disk.bsdName, "disk0")
        XCTAssertEqual(disk.model, "APPLE SSD SM0512L")
        XCTAssertEqual(disk.capacity, 500277790720)
        XCTAssertTrue(disk.isInternal)
        XCTAssertEqual(disk.smartStatus, .passed)
        XCTAssertTrue(disk.attributes.isEmpty)
    }

    func testSMARTStatusFromString() {
        XCTAssertEqual(SMARTStatus.fromString("Verified"), .passed)
        XCTAssertEqual(SMARTStatus.fromString("Failing"), .failing)
        XCTAssertEqual(SMARTStatus.fromString(nil), .unknown)
        XCTAssertEqual(SMARTStatus.fromString(""), .unknown)
    }

    func testDiskInfoFormattedCapacity() {
        let disk = DiskInfo(
            bsdName: "disk1",
            model: "WDC WD10EZEX",
            serial: "WD-WMC123456",
            capacity: 1000204886016,  // 1TB
            deviceProtocol: "SATA",
            isInternal: true,
            smartCapable: true,
            smartStatus: .passed,
            attributes: []
        )
        XCTAssertEqual(disk.formattedCapacity, "1.00 TB")
    }

    func testDiskInfoFormattedCapacityGB() {
        let disk = DiskInfo(
            bsdName: "disk2",
            model: "USB SanDisk",
            serial: "123456",
            capacity: 32000000000,  // 32GB
            deviceProtocol: "USB",
            isInternal: false,
            smartCapable: false,
            smartStatus: .unsupported,
            attributes: []
        )
        XCTAssertEqual(disk.formattedCapacity, "32.00 GB")
    }
}
```

**Step 2: Run test — confirm it fails**

Command: `cd /Users/hexiguan/Project/QDisk && swift test --filter DiskInfoTests`
Expected: FAIL — `'DiskInfo' not found`, `'SMARTStatus' not found`

**Step 3: Write models**

```swift
// Sources/SMARTCore/Models/SMARTStatus.swift
import Foundation

public enum SMARTStatus: Equatable {
    case passed
    case failing
    case unknown
    case unsupported

    public static func fromString(_ string: String?) -> SMARTStatus {
        guard let s = string, !s.isEmpty else { return .unknown }
        switch s.lowercased() {
        case "verified", "passed":
            return .passed
        case "failing":
            return .failing
        default:
            return .unknown
        }
    }

    public var displayString: String {
        switch self {
        case .passed: return "PASSED"
        case .failing: return "FAILING"
        case .unknown: return "Unknown"
        case .unsupported: return "Not Supported"
        }
    }

    public var color: (r: Double, g: Double, b: Double) {
        switch self {
        case .passed: return (0.2, 0.8, 0.3)
        case .failing: return (0.9, 0.2, 0.2)
        case .unknown: return (0.7, 0.7, 0.3)
        case .unsupported: return (0.5, 0.5, 0.5)
        }
    }
}
```

```swift
// Sources/SMARTCore/Models/SMARTAttribute.swift
import Foundation

public enum AttrStatus: Equatable {
    case good      // 绿色 — 远高于阈值
    case warning   // 黄色 — 接近阈值
    case critical  // 红色 — 低于或等于阈值
    case unknown

    public static func evaluate(current: UInt8, worst: UInt8, threshold: UInt8) -> AttrStatus {
        guard threshold > 0 else { return .unknown }
        if current <= threshold { return .critical }
        if worst <= threshold { return .critical }
        if current <= threshold + 10 || worst <= threshold + 10 { return .warning }
        return .good
    }
}

public struct SMARTAttribute: Identifiable, Equatable {
    public let id: UInt8
    public let name: String
    public let current: UInt8
    public let worst: UInt8
    public let threshold: UInt8
    public let rawValue: UInt64
    public var status: AttrStatus

    public init(id: UInt8, name: String, current: UInt8, worst: UInt8, threshold: UInt8, rawValue: UInt64) {
        self.id = id
        self.name = name
        self.current = current
        self.worst = worst
        self.threshold = threshold
        self.rawValue = rawValue
        self.status = AttrStatus.evaluate(current: current, worst: worst, threshold: threshold)
    }

    public var rawValueHex: String {
        String(format: "0x%016llX", rawValue)
    }
}
```

```swift
// Sources/SMARTCore/Models/DiskInfo.swift
import Foundation

public struct DiskInfo: Identifiable, Equatable {
    public let id: String          // BSD name
    public let bsdName: String
    public let model: String
    public let serial: String
    public let capacity: Int64
    public let deviceProtocol: String   // "SATA", "NVMe", "USB", "Unknown"
    public let isInternal: Bool
    public let smartCapable: Bool
    public let smartStatus: SMARTStatus
    public var attributes: [SMARTAttribute]

    public init(
        bsdName: String,
        model: String = "Unknown",
        serial: String = "Unknown",
        capacity: Int64 = 0,
        deviceProtocol: String = "Unknown",
        isInternal: Bool = false,
        smartCapable: Bool = false,
        smartStatus: SMARTStatus = .unknown,
        attributes: [SMARTAttribute] = []
    ) {
        self.id = bsdName
        self.bsdName = bsdName
        self.model = model
        self.serial = serial
        self.capacity = capacity
        self.deviceProtocol = deviceProtocol
        self.isInternal = isInternal
        self.smartCapable = smartCapable
        self.smartStatus = smartStatus
        self.attributes = attributes
    }

    public var formattedCapacity: String {
        let bytes = Double(capacity)
        if bytes >= 1_000_000_000_000 {
            return String(format: "%.2f TB", bytes / 1_000_000_000_000)
        } else if bytes >= 1_000_000_000 {
            return String(format: "%.2f GB", bytes / 1_000_000_000)
        } else if bytes >= 1_000_000 {
            return String(format: "%.2f MB", bytes / 1_000_000)
        } else {
            return "\(capacity) B"
        }
    }
}
```

**Step 4: Run test — confirm it passes**

Command: `cd /Users/hexiguan/Project/QDisk && swift test --filter DiskInfoTests`
Expected: PASS — 4 tests pass

**Step 5: Build**

Command: `cd /Users/hexiguan/Project/QDisk && swift build`
Expected: Build succeeds.

---

## Task 3: Attribute Name Database

**Files:**
- Create: `Sources/SMARTCore/SMARTAttributeNames.swift`
- Create: `Tests/SMARTCoreTests/SMARTAttributeTests.swift`

**Step 1: Write failing test**

```swift
// Tests/SMARTCoreTests/SMARTAttributeTests.swift
import XCTest
@testable import SMARTCore

final class SMARTAttributeTests: XCTestCase {

    func testKnownAttributeNames() {
        XCTAssertEqual(SMARTAttributeNames.name(for: 5), "Reallocated Sectors Count")
        XCTAssertEqual(SMARTAttributeNames.name(for: 194), "Temperature Celsius")
        XCTAssertEqual(SMARTAttributeNames.name(for: 9), "Power-On Hours")
        XCTAssertEqual(SMARTAttributeNames.name(for: 12), "Power Cycle Count")
    }

    func testUnknownAttributeReturnsFormattedID() {
        XCTAssertEqual(SMARTAttributeNames.name(for: 255), "Unknown (ID: 255)")
        XCTAssertEqual(SMARTAttributeNames.name(for: 0), "Unknown (ID: 0)")
    }

    func testAttributeStatusEvaluation() {
        // Far above threshold → good
        XCTAssertEqual(AttrStatus.evaluate(current: 100, worst: 98, threshold: 50), .good)
        // Close to threshold → warning
        XCTAssertEqual(AttrStatus.evaluate(current: 58, worst: 55, threshold: 50), .warning)
        // At threshold → critical
        XCTAssertEqual(AttrStatus.evaluate(current: 50, worst: 50, threshold: 50), .critical)
        // Below threshold → critical
        XCTAssertEqual(AttrStatus.evaluate(current: 45, worst: 40, threshold: 50), .critical)
        // Worst near threshold, current ok → warning
        XCTAssertEqual(AttrStatus.evaluate(current: 80, worst: 55, threshold: 50), .warning)
        // Zero threshold → unknown
        XCTAssertEqual(AttrStatus.evaluate(current: 100, worst: 100, threshold: 0), .unknown)
    }

    func testSMARTAttributeEquality() {
        let a = SMARTAttribute(id: 5, name: "Test", current: 100, worst: 90, threshold: 50, rawValue: 0)
        let b = SMARTAttribute(id: 5, name: "Test", current: 100, worst: 90, threshold: 50, rawValue: 0)
        XCTAssertEqual(a, b)
    }

    func testRawValueHex() {
        let attr = SMARTAttribute(id: 9, name: "Power-On Hours", current: 80, worst: 75, threshold: 0, rawValue: 12345)
        XCTAssertEqual(attr.rawValueHex, "0x0000000000003039")
    }
}
```

**Step 2: Run test — confirm it fails**

Command: `cd /Users/hexiguan/Project/QDisk && swift test --filter SMARTAttributeTests`
Expected: FAIL — `SMARTAttributeNames` not found

**Step 3: Write attribute name database**

```swift
// Sources/SMARTCore/SMARTAttributeNames.swift
import Foundation

public enum SMARTAttributeNames {
    private static let names: [UInt8: String] = [
        1: "Read Error Rate",
        2: "Throughput Performance",
        3: "Spin-Up Time",
        4: "Start/Stop Count",
        5: "Reallocated Sectors Count",
        6: "Read Channel Margin",
        7: "Seek Error Rate",
        8: "Seek Time Performance",
        9: "Power-On Hours",
        10: "Spin Retry Count",
        11: "Recalibration Retries",
        12: "Power Cycle Count",
        13: "Soft Read Error Rate",
        100: "Erase/Program Cycles",
        101: "Program Fail Count (SSD)",
        102: "Erase Fail Count (SSD)",
        103: "Wear Leveling Count",
        104: "Unexpected Power Loss Count",
        105: "Unused Reserved Blocks",
        160: "Uncorrectable Error Count",
        161: "Spare Blocks Remaining",
        163: "Available Reserved Space",
        164: "Total Erase Count",
        165: "Maximum Erase Count",
        168: "SATA PHY Error Count",
        169: "Remaining Lifetime % (SSD)",
        170: "Available Spare (SSD)",
        171: "SSD Program Fail Count",
        172: "SSD Erase Fail Count",
        173: "SSD Wear Leveling Count",
        174: "Unexpected Power Loss",
        175: "Power Loss Protection Failure",
        177: "Wear Range Delta",
        179: "Used Reserved Block Count (Total)",
        180: "Unused Reserved Block Count (Total)",
        181: "Program Fail Count (Total)",
        182: "Erase Fail Count",
        183: "SATA Downshift Error Count",
        184: "End-to-End Error Count",
        185: "Head Stability",
        186: "Induced Op-Vibration Detection",
        187: "Reported Uncorrectable Errors",
        188: "Command Timeout",
        189: "High Fly Writes",
        190: "Airflow Temperature",
        191: "G-Sense Error Rate",
        192: "Power-Off Retract Count",
        193: "Load/Unload Cycle Count",
        194: "Temperature Celsius",
        195: "Hardware ECC Recovered",
        196: "Reallocation Event Count",
        197: "Current Pending Sector Count",
        198: "Offline Uncorrectable Sector Count",
        199: "UDMA CRC Error Count",
        200: "Write Error Rate / Multi-Zone Error Rate",
        201: "Soft Read Error Rate (Uncorrected)",
        202: "Data Address Mark Errors",
        203: "Run Out Cancel",
        204: "Soft ECC Correction",
        205: "Thermal Asperity Rate",
        206: "Flying Height",
        207: "Spin High Current",
        208: "Spin Buzz",
        209: "Offline Seek Performance",
        220: "Disk Shift",
        221: "G-Sense Error Rate (HDD)",
        222: "Loaded Hours",
        223: "Load/Unload Retry Count",
        224: "Load Friction",
        225: "Load/Unload Cycle Count (HDD)",
        226: "Load-In Time",
        227: "Torque Amplification Count",
        228: "Power-Off Retract Cycle",
        230: "GMR Head Amplitude",
        231: "Life Left (SSD)",
        232: "Endurance Remaining",
        233: "Media Wearout Indicator",
        234: "Average Erase Count / NAND Writes",
        235: "Good Block Count",
        240: "Head Flying Hours",
        241: "Total LBAs Written",
        242: "Total LBAs Read",
        243: "Total NAND Writes (GiB)",
        244: "Power Saving Mode Count",
        245: "Spin-Up Current",
        246: "Unknown Reserved",
        247: "Unknown Reserved",
        248: "Unknown Reserved",
        249: "Unknown Reserved",
        250: "Read Error Retry Rate",
        251: "Minimum Spares Remaining",
        252: "Newly Added Bad Flash Block",
        254: "Free Fall Protection Count",
    ]

    public static func name(for id: UInt8) -> String {
        if let name = names[id] {
            return name
        }
        // NVMe critical warning
        if id == 0 {
            return "Critical Warning"
        }
        return "Unknown (ID: \(id))"
    }
}
```

**Step 4: Run test — confirm it passes**

Command: `cd /Users/hexiguan/Project/QDisk && swift test --filter SMARTAttributeTests`
Expected: PASS — 5 tests pass

**Step 5: Build**

Command: `cd /Users/hexiguan/Project/QDisk && swift build`
Expected: Build succeeds.

---

## Task 4: IOKit Device Discovery (SMARTService)

**Files:**
- Create: `Sources/SMARTCore/SMARTService.swift`
- Create: `Sources/SMARTCore/ATACommand.swift`
- Create: `Sources/SMARTCore/NVMeCommand.swift`
- Create: `Tests/SMARTCoreTests/SMARTServiceTests.swift`

**Step 1: Write failing test**

```swift
// Tests/SMARTCoreTests/SMARTServiceTests.swift
import XCTest
@testable import SMARTCore

final class SMARTServiceTests: XCTestCase {

    func testServiceCanBeCreated() {
        let service = SMARTService()
        XCTAssertNotNil(service)
    }

    func testDiscoverDevicesReturnsArray() {
        let service = SMARTService()
        let devices = service.discoverDevices()
        // At minimum on a real Mac, we should find at least the boot disk
        // In test environments without IOKit access, this may be empty
        XCTAssertNotNil(devices)
    }

    func testATAIdentifyDataParsing() {
        // Simulated ATA IDENTIFY response (512 bytes)
        // We'll test the size validation first
        let emptyData = Data(count: 512)
        let result = ATACommand.parseIdentifyData(emptyData)
        XCTAssertNotNil(result)  // Should return struct with empty-ish fields
    }

    func testSMARTReadDataParsing() {
        // A typical ATA SMART READ DATA response = 512 bytes
        // Bytes 0-1: revision
        // Bytes 2-361: 30 attribute entries (12 bytes each)
        // Byte 362: offline data collection status
        let rawAttrBytes: [UInt8] = [
            // Byte 0-1: revision = 0x000A
            0x0A, 0x00,
            // Byte 2-13: Attribute 1 (ID=0x01, flags=0x002F, current=100, worst=100, raw=0)
            0x01, 0x2F, 0x00, 0x64, 0x64, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
            // Bytes 14-373: fill remaining attribute entries with zeros
        ]
        // Extend to 512 bytes
        var data = Data(rawAttrBytes)
        data.append(Data(count: 512 - data.count))

        let attrs = ATACommand.parseSMARTAttributes(data)
        XCTAssertFalse(attrs.isEmpty)
        XCTAssertEqual(attrs[0].id, 1)
        XCTAssertEqual(attrs[0].current, 100)
        XCTAssertEqual(attrs[0].worst, 100)
        XCTAssertEqual(attrs[0].rawValue, 0)
    }

    func testNVMeLogPageParsing() {
        // NVMe SMART / Health Information log page (LID 0x02)
        // Byte 0: Critical Warning
        // Bytes 1-2: Temperature (composite)
        // Byte 3: Available Spare
        // Bytes 4-5: Available Spare Threshold
        // Byte 6: Percentage Used
        // Bytes 7-31: Reserved
        // Bytes 32-47: Data Units Read
        // Bytes 48-63: Data Units Written
        // ...
        var rawData = Data(count: 512)
        // Set Critical Warning = 0x00 (normal)
        rawData[0] = 0x00
        // Temperature = 303 (30°C) = 0x012F → LE: 0x2F, 0x01
        rawData[1] = 0x2F  // low byte
        rawData[2] = 0x01  // high byte = 303K
        // Available Spare = 100%
        rawData[3] = 100
        // Available Spare Threshold = 10
        rawData[4] = 10
        // Percentage Used = 5
        rawData[5] = 5

        let attrs = NVMeCommand.parseSMARTLogPage(rawData)
        XCTAssertFalse(attrs.isEmpty)
        // Should create attributes for: Critical Warning, Temperature, Available Spare, etc.
        let tempAttr = attrs.first { $0.name.contains("Temperature") }
        XCTAssertNotNil(tempAttr)
        // Temperature in Kelvin - 273 = Celsius
        // 303 - 273 = 30°C
        XCTAssertEqual(tempAttr!.rawValue, 30)
    }
}
```

**Step 2: Run test — confirm it fails**

Command: `cd /Users/hexiguan/Project/QDisk && swift test --filter SMARTServiceTests`
Expected: FAIL — `SMARTService`, `ATACommand`, `NVMeCommand` not found

**Step 3: Write ATACommand**

```swift
// Sources/SMARTCore/ATACommand.swift
import Foundation

public enum ATACommand {

    /// Parse ATA SMART READ DATA response (512 bytes)
    /// Returns array of SMARTAttribute entries
    public static func parseSMARTAttributes(_ data: Data) -> [SMARTAttribute] {
        guard data.count >= 362 else { return [] }
        let bytes = [UInt8](data)

        var attributes: [SMARTAttribute] = []
        // 30 attribute entries, each 12 bytes, starting at offset 2
        for i in 0..<30 {
            let offset = 2 + (i * 12)
            guard offset + 11 < bytes.count else { break }

            let id = bytes[offset]
            guard id > 0 else { continue }

            let flags = (UInt16(bytes[offset + 1]) << 8) | UInt16(bytes[offset + 2])
            // Only process attributes where current value is meaningful
            let current = bytes[offset + 3]
            let worst = bytes[offset + 4]

            // Raw value: bytes 5-10 (6 bytes, big-endian)
            var rawValue: UInt64 = 0
            for j in 0..<6 {
                rawValue = (rawValue << 8) | UInt64(bytes[offset + 5 + j])
            }

            let threshold: UInt8
            // Some drives store threshold differently; check flags byte
            if flags & 0x0010 != 0 {
                // Threshold is valid
                threshold = 0  // Will be filled from bytes after attributes if available
            } else {
                threshold = 0
            }

            let name = SMARTAttributeNames.name(for: id)
            attributes.append(SMARTAttribute(
                id: id,
                name: name,
                current: current,
                worst: worst,
                threshold: threshold,
                rawValue: rawValue
            ))
        }
        return attributes
    }

    /// Parse ATA IDENTIFY DEVICE response (512 bytes)
    public static func parseIdentifyData(_ data: Data) -> (model: String, serial: String)? {
        guard data.count >= 512 else { return nil }
        let bytes = [UInt8](data)

        // Model: Words 27-46 (54 bytes, 27 words, big-endian byte swap each word)
        var model = ""
        for i in stride(from: 54, to: 54 + 40, by: 2) {
            guard i + 1 < bytes.count else { break }
            // ATA words are big-endian; swap to get ASCII order
            let high = bytes[i + 1]
            let low = bytes[i]
            if high == 0 && low == 0 { continue }
            model.append(Character(UnicodeScalar(high)))
            if low != 0 { model.append(Character(UnicodeScalar(low))) }
        }
        model = model.trimmingCharacters(in: .whitespaces)

        // Serial: Words 10-19 (20 bytes, 10 words)
        var serial = ""
        for i in stride(from: 20, to: 20 + 20, by: 2) {
            guard i + 1 < bytes.count else { break }
            let high = bytes[i + 1]
            let low = bytes[i]
            if high == 0 && low == 0 { continue }
            serial.append(Character(UnicodeScalar(high)))
            if low != 0 { serial.append(Character(UnicodeScalar(low))) }
        }
        serial = serial.trimmingCharacters(in: .whitespaces)

        return (model: model, serial: serial)
    }
}
```

```swift
// Sources/SMARTCore/NVMeCommand.swift
import Foundation

public enum NVMeCommand {

    /// Parse NVMe SMART / Health Information Log (LID 0x02)
    /// Returns SMART-like attributes
    public static func parseSMARTLogPage(_ data: Data) -> [SMARTAttribute] {
        guard data.count >= 512 else { return [] }
        let bytes = [UInt8](data)

        var attributes: [SMARTAttribute] = []

        // Byte 0: Critical Warning
        let criticalWarning = bytes[0]
        let cwCurrent = criticalWarning == 0 ? UInt8(100) : UInt8(0)
        attributes.append(SMARTAttribute(
            id: 0, name: "Critical Warning",
            current: cwCurrent, worst: cwCurrent, threshold: 10,
            rawValue: UInt64(criticalWarning)
        ))

        // Bytes 1-2: Composite Temperature (Kelvin)
        let tempK = (UInt16(bytes[1]) | (UInt16(bytes[2]) << 8))
        let tempC = Int(tempK) - 273
        attributes.append(SMARTAttribute(
            id: 194, name: "Temperature Celsius",
            current: UInt8(min(100, max(0, 100 - abs(tempC - 25)))), worst: 0, threshold: 0,
            rawValue: UInt64(tempC)
        ))

        // Byte 3: Available Spare
        let availableSpare = bytes[3]
        attributes.append(SMARTAttribute(
            id: 4, name: "Available Spare",
            current: availableSpare, worst: 0, threshold: 10,
            rawValue: UInt64(availableSpare)
        ))

        // Bytes 4-5: Available Spare Threshold
        let spareThreshold = bytes[4]
        attributes.append(SMARTAttribute(
            id: 5, name: "Available Spare Threshold",
            current: spareThreshold, worst: 0, threshold: 0,
            rawValue: UInt64(spareThreshold)
        ))

        // Byte 6: Percentage Used
        let percentageUsed = bytes[5]
        attributes.append(SMARTAttribute(
            id: 231, name: "Percentage Used",
            current: UInt8(min(100, max(0, 100 - Int(percentageUsed)))), worst: 0, threshold: 0,
            rawValue: UInt64(percentageUsed)
        ))

        // Bytes 32-47: Data Units Read (little-endian 16 bytes as UInt128, take low 8)
        var dataUnitsRead: UInt64 = 0
        for i in 0..<8 {
            dataUnitsRead |= UInt64(bytes[32 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 242, name: "Data Units Read",
            current: 0, worst: 0, threshold: 0,
            rawValue: dataUnitsRead
        ))

        // Bytes 48-63: Data Units Written
        var dataUnitsWritten: UInt64 = 0
        for i in 0..<8 {
            dataUnitsWritten |= UInt64(bytes[48 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 241, name: "Data Units Written",
            current: 0, worst: 0, threshold: 0,
            rawValue: dataUnitsWritten
        ))

        // Bytes 64-79: Host Read Commands
        var hostReads: UInt64 = 0
        for i in 0..<8 {
            hostReads |= UInt64(bytes[64 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 243, name: "Host Read Commands",
            current: 0, worst: 0, threshold: 0,
            rawValue: hostReads
        ))

        // Bytes 80-95: Host Write Commands
        var hostWrites: UInt64 = 0
        for i in 0..<8 {
            hostWrites |= UInt64(bytes[80 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 244, name: "Host Write Commands",
            current: 0, worst: 0, threshold: 0,
            rawValue: hostWrites
        ))

        // Bytes 96-111: Controller Busy Time (minutes)
        var busyTime: UInt64 = 0
        for i in 0..<8 {
            busyTime |= UInt64(bytes[96 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 245, name: "Controller Busy Time (min)",
            current: 0, worst: 0, threshold: 0,
            rawValue: busyTime
        ))

        // Bytes 112-127: Power Cycles
        var powerCycles: UInt64 = 0
        for i in 0..<8 {
            powerCycles |= UInt64(bytes[112 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 12, name: "Power Cycles",
            current: 0, worst: 0, threshold: 0,
            rawValue: powerCycles
        ))

        // Bytes 128-143: Power On Hours
        var powerOnHours: UInt64 = 0
        for i in 0..<8 {
            powerOnHours |= UInt64(bytes[128 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 9, name: "Power-On Hours",
            current: 0, worst: 0, threshold: 0,
            rawValue: powerOnHours
        ))

        // Bytes 144-159: Unsafe Shutdowns
        var unsafeShutdowns: UInt64 = 0
        for i in 0..<8 {
            unsafeShutdowns |= UInt64(bytes[144 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 104, name: "Unsafe Shutdowns",
            current: 0, worst: 0, threshold: 0,
            rawValue: unsafeShutdowns
        ))

        // Bytes 160-175: Media Errors
        var mediaErrors: UInt64 = 0
        for i in 0..<8 {
            mediaErrors |= UInt64(bytes[160 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 187, name: "Media Errors",
            current: 0, worst: 0, threshold: 0,
            rawValue: mediaErrors
        ))

        // Bytes 176-191: Number of Error Information Log Entries
        var errorLogEntries: UInt64 = 0
        for i in 0..<8 {
            errorLogEntries |= UInt64(bytes[176 + i]) << (i * 8)
        }
        attributes.append(SMARTAttribute(
            id: 188, name: "Error Log Entries",
            current: 0, worst: 0, threshold: 0,
            rawValue: errorLogEntries
        ))

        return attributes
    }
}
```

```swift
// Sources/SMARTCore/SMARTService.swift
import Foundation
import IOKit

/// Service for discovering storage devices and reading SMART data via IOKit
public class SMARTService {

    public init() {}

    /// Discover all IOBlockStorageDevice entries and collect SMART-capable disk info
    public func discoverDevices() -> [DiskInfo] {
        var disks: [DiskInfo] = []

        // Get master port
        var masterPort: mach_port_t = 0
        guard IOMainPort(bootstrap_port, &masterPort) == KERN_SUCCESS else {
            return disks
        }

        // Create matching dictionary for IOBlockStorageDevice
        guard let matchingDict = IOServiceMatching("IOBlockStorageDevice") else {
            return disks
        }

        // Get matching services
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(masterPort, matchingDict, &iterator) == KERN_SUCCESS else {
            return disks
        }
        defer { IOObjectRelease(iterator) }

        while case let device = IOIteratorNext(iterator), device != IO_OBJECT_NULL {
            defer { IOObjectRelease(device) }

            guard let diskInfo = createDiskInfo(from: device, masterPort: masterPort) else {
                continue
            }
            disks.append(diskInfo)
        }

        return disks
    }

    /// Read full SMART attributes for a disk
    public func readSMARTAttributes(for bsdName: String) -> [SMARTAttribute] {
        var masterPort: mach_port_t = 0
        guard IOMainPort(bootstrap_port, &masterPort) == KERN_SUCCESS else {
            return []
        }

        // Find the IOBlockStorageDevice by BSD name
        guard let device = findDevice(bsdName: bsdName, masterPort: masterPort) else {
            return []
        }
        defer { IOObjectRelease(device) }

        return readSMARTData(device: device)
    }

    // MARK: - Private

    private func createDiskInfo(from device: io_service_t, masterPort: mach_port_t) -> DiskInfo? {
        // Get device properties
        var properties: Unmanaged<CFMutableDictionary>?
        let propsResult = IORegistryEntryCreateCFProperties(
            device, &properties, kCFAllocatorDefault, 0
        )
        guard propsResult == KERN_SUCCESS, let props = properties?.takeRetainedValue() as? [String: Any] else {
            return nil
        }

        // Extract basic info from properties
        let bsdName = props["BSD Name"] as? String ?? "unknown"
        let model = props[kIOPropertyProductNameKey] as? String
                    ?? props["Device Characteristics"] as? String
                    ?? "Unknown"
        let serial = props["Serial Number"] as? String ?? "Unknown"
        let capacity = props["Size"] as? Int64 ?? 0

        // Determine protocol
        let deviceProtocol = guessProtocol(from: props, device: device)

        // Internal check
        let isInternal = props["Physical Interconnect Location"] as? String == "Internal"
                       || bsdName.hasPrefix("disk0")  // Heuristic: disk0 is usually internal

        // SMART capability
        let smartCapable = (props["SMART Capable"] as? Bool) ?? false

        // SMART status
        let smartStatusRaw = props["SMART Status"] as? String
        let smartStatus = SMARTStatus.fromString(smartStatusRaw)

        return DiskInfo(
            bsdName: bsdName,
            model: model,
            serial: serial,
            capacity: capacity,
            deviceProtocol: deviceProtocol,
            isInternal: isInternal,
            smartCapable: smartCapable,
            smartStatus: smartStatus,
            attributes: []
        )
    }

    private func guessProtocol(from props: [String: Any], device: io_service_t) -> String {
        // Check for NVMe by looking at parent entries
        if let protocolStr = props["Protocol Characteristics"] as? [String: Any],
           let type = protocolStr["Physical Interconnect"] as? String {
            return type
        }

        // Fallback: look at the IORegistry parent chain for NVMe vs SATA
        var parentIterator: io_iterator_t = 0
        let plane = "IOService"
        IORegistryEntryGetParentIterator(device, plane, &parentIterator)
        defer { if parentIterator != 0 { IOObjectRelease(parentIterator) } }

        while case let parent = IOIteratorNext(parentIterator), parent != IO_OBJECT_NULL {
            defer { IOObjectRelease(parent) }
            var className: [CChar] = Array(repeating: 0, count: 256)
            IOObjectGetClass(parent, &className)
            let classNameStr = String(cString: className)

            if classNameStr.contains("NVMe") { return "NVMe" }
            if classNameStr.contains("SATA") || classNameStr.contains("AHCI") { return "SATA" }
            if classNameStr.contains("USB") { return "USB" }
        }

        return "Unknown"
    }

    private func findDevice(bsdName: String, masterPort: mach_port_t) -> io_service_t? {
        guard let matchingDict = IOBSDNameMatching(masterPort, 0, bsdName) else {
            return nil
        }
        let device = IOServiceGetMatchingService(masterPort, matchingDict)
        guard device != IO_OBJECT_NULL else { return nil }

        // Navigate up to IOBlockStorageDevice parent
        var parent: io_registry_entry_t = device
        var maxDepth = 5
        while maxDepth > 0 {
            var properties: Unmanaged<CFMutableDictionary>?
            IORegistryEntryCreateCFProperties(parent, &properties, kCFAllocatorDefault, 0)
            if let props = properties?.takeRetainedValue() as? [String: Any],
               props["SMART Capable"] != nil {
                // Found the block storage device node
                return parent
            }

            var nextParent: io_registry_entry_t = 0
            let kr = IORegistryEntryGetParentEntry(parent, "IOService", &nextParent)
            if kr != KERN_SUCCESS || nextParent == IO_OBJECT_NULL { break }
            if parent != device { IOObjectRelease(parent) }
            parent = nextParent
            maxDepth -= 1
        }
        if parent != device { IOObjectRelease(parent) }
        return nil
    }

    private func readSMARTData(device: io_service_t) -> [SMARTAttribute] {
        var attributes: [SMARTAttribute] = []

        // Determine if NVMe or SATA
        var className: [CChar] = Array(repeating: 0, count: 256)
        IOObjectGetClass(device, &className)
        let classStr = String(cString: className)
        let isNVMe = classStr.contains("NVMe")

        if isNVMe {
            attributes = readNVMeSMART(device: device)
        } else {
            attributes = readATASMART(device: device)
        }

        return attributes
    }

    private func readATASMART(device: io_service_t) -> [SMARTAttribute] {
        // Open IOUserClient for the device
        var connect: io_connect_t = 0
        let kr = IOServiceOpen(device, mach_task_self_, 0, &connect)
        guard kr == KERN_SUCCESS else { return [] }
        defer { IOServiceClose(connect) }

        // Use IOConnectCallStructMethod to send ATA SMART READ DATA command
        // The specific selector for ATA pass-through varies by driver
        // Try typical ATA SMART selector values
        let selectors: [UInt32] = [0, 2, 3, 0x10]

        for selector in selectors {
            // ATA SMART READ DATA command
            let ataCommand: [UInt8] = [
                0xB0,  // SMART
                0xD0,  // READ DATA
                0x00,  // Feature = 0
                0x01,  // Sector count = 1
                0x4F,  // LBA low = 0x4F (signature)
                0xC2,  // LBA mid = 0xC2 (signature)
                0xA0,  // LBA high = device
                0x00,  // Reserved
            ]

            var outputStruct = [UInt8](repeating: 0, count: 512)
            var outputSize = outputStruct.count

            let result = ataCommand.withUnsafeBytes { cmdPtr in
                outputStruct.withUnsafeMutableBytes { outPtr in
                    var outSz = outputSize
                    return IOConnectCallStructMethod(
                        connect, selector,
                        cmdPtr.baseAddress!, cmdPtr.count,
                        outPtr.baseAddress!, &outSz
                    )
                }
            }

            if result == KERN_SUCCESS && outputSize >= 512 {
                let data = Data(outputStruct)
                let attrs = ATACommand.parseSMARTAttributes(data)
                if !attrs.isEmpty { return attrs }
            }
        }

        return []
    }

    private func readNVMeSMART(device: io_service_t) -> [SMARTAttribute] {
        // For NVMe, try to read SMART log page via IORegistry properties
        // as well as attempting NVMe user client access

        var connect: io_connect_t = 0
        let kr = IOServiceOpen(device, mach_task_self_, 0, &connect)
        guard kr == KERN_SUCCESS else {
            // Fall back to IORegistry properties
            return readNVMeSMARTFromProperties(device: device)
        }
        defer { IOServiceClose(connect) }

        // NVMe GetLogPage command for LID 0x02 (SMART/Health Information)
        // Command Dword 10 (CDW10): 0x0200007F
        //    Bits 7:0 = LID (0x02)
        //    Bits 11:8 = LSP (0 = normal log)
        //    Bits 15:12 = Reserved
        //    Bits 31:16 = Number of Dwords - 1 (0x7F = 128 dwords = 512 bytes)
        let getLogPageSelector: UInt32 = 1

        // Input: CDW10 encoded for LID=0x02
        let cdw10: UInt64 = 0x0200007F // LID=0x02, NumDwords-1=127

        var inputScalar: [UInt64] = [cdw10, 0, 0]
        var inputScalarCnt: UInt32 = 1
        var outputStruct = [UInt8](repeating: 0, count: 512)
        var outputStructCnt = outputStruct.count

        let result = inputScalar.withUnsafeBytes { inScalarPtr in
            outputStruct.withUnsafeMutableBytes { outPtr in
                var outCnt = outputStructCnt
                var inCnt = inputScalarCnt
                return IOConnectCallMethod(
                    connect, getLogPageSelector,
                    inScalarPtr.baseAddress?.assumingMemoryBound(to: UInt64.self), inCnt,
                    nil, 0,  // No input struct
                    nil, nil,  // No output scalar
                    outPtr.baseAddress, &outCnt
                )
            }
        }

        if result == KERN_SUCCESS {
            let data = Data(outputStruct)
            let attrs = NVMeCommand.parseSMARTLogPage(data)
            if !attrs.isEmpty { return attrs }
        }

        // Fall back to properties
        return readNVMeSMARTFromProperties(device: device)
    }

    private func readNVMeSMARTFromProperties(device: io_service_t) -> [SMARTAttribute] {
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(device, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = properties?.takeRetainedValue() as? [String: Any] else {
            return []
        }

        var attrs: [SMARTAttribute] = []

        // NVMe-specific properties
        if let criticalWarning = props["Critical Warning"] as? UInt8 {
            attrs.append(SMARTAttribute(id: 0, name: "Critical Warning",
                current: criticalWarning == 0 ? 100 : 0, worst: 0, threshold: 10,
                rawValue: UInt64(criticalWarning)))
        }

        if let tempK = props["Temperature"] as? UInt8 {
            let tempC = Int(tempK) - 273
            attrs.append(SMARTAttribute(id: 194, name: "Temperature Celsius",
                current: UInt8(min(100, max(0, 100 - abs(tempC - 25)))), worst: 0, threshold: 0,
                rawValue: UInt64(tempC)))
        }

        if let pctUsed = props["Percentage Used"] as? UInt8 {
            attrs.append(SMARTAttribute(id: 231, name: "Percentage Used",
                current: UInt8(100 - min(100, Int(pctUsed))), worst: 0, threshold: 0,
                rawValue: UInt64(pctUsed)))
        }

        return attrs
    }
}
```

**Step 4: Run test — confirm it passes**

Command: `cd /Users/hexiguan/Project/QDisk && swift test --filter SMARTServiceTests`
Expected: PASS — parsing tests pass; `discoverDevices` may return empty array in sandboxed test environment

**Step 5: Update Package.swift to add IOKit dependency for SMARTCore**

Modify Package.swift to add library dependencies (IOKit is a system library, accessible via `import IOKit` on macOS — no Package.swift changes needed beyond the macOS platform target).

Command: `cd /Users/hexiguan/Project/QDisk && swift build`
Expected: Build succeeds for SMARTCore.

---

## Task 5: ViewModel

**Files:**
- Create: `Sources/QDiskApp/ViewModel/SMARTViewModel.swift`

> **Note:** At this point, we add the `QDiskApp` target to Package.swift, then build the ViewModel.

**Add QDiskApp target to Package.swift:**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "QDisk",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "SMARTCore"
        ),
        .testTarget(
            name: "SMARTCoreTests",
            dependencies: ["SMARTCore"]
        ),
        .executableTarget(
            name: "QDiskApp",
            dependencies: ["SMARTCore"]
        ),
        .testTarget(
            name: "QDiskAppTests",
            dependencies: ["QDiskApp"]
        ),
    ]
)
```

```swift
// Sources/QDiskApp/ViewModel/SMARTViewModel.swift
import SwiftUI
import Combine
import SMARTCore

@MainActor
public final class SMARTViewModel: ObservableObject {

    @Published public var disks: [DiskInfo] = []
    @Published public var selectedDisk: DiskInfo? = nil
    @Published public var isLoading = false
    @Published public var loadingDisk: String? = nil
    @Published public var errorMessage: String? = nil

    private let service = SMARTService()

    public init() {}

    public func refresh() {
        isLoading = true
        errorMessage = nil

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let discovered = self.service.discoverDevices()

            Task { @MainActor in
                self.disks = discovered
                if discovered.isEmpty {
                    self.errorMessage = "No SMART-capable storage devices found."
                }
                self.isLoading = false
            }
        }
    }

    public func selectDisk(_ disk: DiskInfo) {
        selectedDisk = disk

        // Load SMART attributes if not already loaded
        guard disk.smartCapable && disk.attributes.isEmpty else { return }
        guard loadingDisk == nil else { return }

        loadingDisk = disk.bsdName

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let attrs = self.service.readSMARTAttributes(for: disk.bsdName)

            Task { @MainActor in
                if let index = self.disks.firstIndex(where: { $0.id == disk.id }) {
                    self.disks[index].attributes = attrs
                    if self.selectedDisk?.id == disk.id {
                        self.selectedDisk = self.disks[index]
                    }
                }
                self.loadingDisk = nil
            }
        }
    }
}
```

**Step 1: Build**

Command: `cd /Users/hexiguan/Project/QDisk && swift build`
Expected: Build succeeds for both SMARTCore and QDiskApp targets.

---

## Task 6 (parallel): SwiftUI Views

**Files:**
- Create: `Sources/QDiskApp/QDiskApp.swift`
- Create: `Sources/QDiskApp/Views/ContentView.swift`
- Create: `Sources/QDiskApp/Views/DiskListView.swift`
- Create: `Sources/QDiskApp/Views/DiskDetailView.swift`
- Create: `Sources/QDiskApp/Views/HealthOverviewView.swift`
- Create: `Sources/QDiskApp/Views/SMARTAttributeTable.swift`

```swift
// Sources/QDiskApp/QDiskApp.swift
import SwiftUI

@main
struct QDiskApp: App {
    @StateObject private var viewModel = SMARTViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .frame(minWidth: 900, minHeight: 600)
                .onAppear {
                    viewModel.refresh()
                }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .sidebar) {
                Button("Refresh") {
                    viewModel.refresh()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}
```

```swift
// Sources/QDiskApp/Views/ContentView.swift
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var viewModel: SMARTViewModel

    var body: some View {
        NavigationSplitView {
            DiskListView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 250)
        } detail: {
            if let disk = viewModel.selectedDisk {
                DiskDetailView(disk: disk)
            } else {
                EmptyStateView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: { viewModel.refresh() }) {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(viewModel.isLoading)
                .help("Refresh disk list")
            }
        }
        .alert("Error", isPresented: .constant(viewModel.errorMessage != nil)) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}

struct EmptyStateView: View {
    @EnvironmentObject var viewModel: SMARTViewModel

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "internaldrive")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("Select a disk from the sidebar")
                .font(.title2)
                .foregroundColor(.secondary)
            Text("to view SMART information")
                .foregroundColor(.secondary)
            if viewModel.isLoading {
                ProgressView()
                    .padding(.top)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
```

```swift
// Sources/QDiskApp/Views/DiskListView.swift
import SwiftUI

struct DiskListView: View {
    @EnvironmentObject var viewModel: SMARTViewModel

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.isLoading {
                ProgressView("Scanning...")
                    .padding()
            }

            if viewModel.disks.isEmpty && !viewModel.isLoading {
                ContentUnavailableView(
                    "No Drives Found",
                    systemImage: "internaldrive",
                    description: Text("No storage devices detected.")
                )
            } else {
                List(viewModel.disks, selection: $viewModel.selectedDisk) { disk in
                    DiskRow(disk: disk)
                        .tag(disk)
                }
            }
        }
        .navigationTitle("Drives")
    }
}

struct DiskRow: View {
    let disk: DiskInfo

    var body: some View {
        HStack(spacing: 12) {
            // Health status indicator
            Circle()
                .fill(statusColor)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(disk.bsdName)
                        .font(.headline)
                    Text(disk.deviceProtocol)
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.quaternary))
                }
                Text(disk.model)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Text(disk.formattedCapacity)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                if disk.smartCapable {
                    Text(disk.smartStatus.displayString)
                        .font(.caption)
                        .bold()
                        .foregroundColor(statusColor)
                } else {
                    Text("—")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var statusColor: Color {
        switch disk.smartStatus {
        case .passed:
            return .green
        case .failing:
            return .red
        case .unknown:
            return .yellow
        case .unsupported:
            return .gray
        }
    }
}
```

```swift
// Sources/QDiskApp/Views/DiskDetailView.swift
import SwiftUI
import SMARTCore

struct DiskDetailView: View {
    let disk: DiskInfo
    @EnvironmentObject var viewModel: SMARTViewModel
    @State private var showRawValues = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(disk.bsdName)
                            .font(.largeTitle)
                        Text(disk.model)
                            .font(.title3)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        Label(disk.deviceProtocol, systemImage: "cpu")
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(.quaternary))
                        Label(disk.isInternal ? "Internal" : "External",
                              systemImage: disk.isInternal ? "macmini" : "externaldrive")
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(.quaternary))
                    }
                }

                Divider()

                // Health Overview
                HealthOverviewView(disk: disk)

                Divider()

                // SMART Attributes
                if disk.smartCapable {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("SMART Attributes")
                                .font(.headline)
                            Spacer()
                            Toggle("Raw Values", isOn: $showRawValues)
                                .toggleStyle(.switch)
                                .controlSize(.small)
                            if viewModel.loadingDisk == disk.bsdName {
                                ProgressView()
                                    .scaleEffect(0.7)
                                    .frame(width: 20, height: 20)
                            }
                        }

                        if disk.attributes.isEmpty && viewModel.loadingDisk != disk.bsdName {
                            Button("Load SMART Attributes") {
                                viewModel.selectDisk(disk)
                            }
                            .buttonStyle(.bordered)
                        } else {
                            SMARTAttributeTable(
                                attributes: disk.attributes,
                                showRawValues: showRawValues
                            )
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SMART Not Supported")
                            .font(.headline)
                        Text("This device does not support SMART or SMART data is not accessible via the current interface (e.g., some USB bridges do not support SMART pass-through).")
                            .font(.callout)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding()
        }
    }
}
```

```swift
// Sources/QDiskApp/Views/HealthOverviewView.swift
import SwiftUI
import SMARTCore

struct HealthOverviewView: View {
    let disk: DiskInfo

    var body: some View {
        HStack(spacing: 32) {
            // Status circle
            ZStack {
                Circle()
                    .stroke(statusColor.opacity(0.2), lineWidth: 12)
                    .frame(width: 80, height: 80)
                Circle()
                    .trim(from: 0, to: healthFraction)
                    .stroke(statusColor, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .frame(width: 80, height: 80)
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(disk.smartStatus.displayString)
                        .font(.caption2)
                        .bold()
                        .foregroundColor(statusColor)
                }
            }

            // Key metrics
            VStack(alignment: .leading, spacing: 8) {
                InfoRow(label: "Model", value: disk.model)
                InfoRow(label: "Serial", value: disk.serial)
                InfoRow(label: "Capacity", value: disk.formattedCapacity)
                InfoRow(label: "Protocol", value: disk.deviceProtocol)
            }
            .font(.callout)

            // Temperature if available
            if let tempAttr = disk.attributes.first(where: { $0.name.contains("Temperature") }) {
                VStack(spacing: 4) {
                    Text("\(tempAttr.rawValue)°C")
                        .font(.system(size: 32, weight: .light))
                    Text("Temperature")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quinary))
    }

    private var healthFraction: Double {
        switch disk.smartStatus {
        case .passed: return 1.0
        case .failing: return 0.2
        case .unknown: return 0.5
        case .unsupported: return 0.0
        }
    }

    private var statusColor: Color {
        switch disk.smartStatus {
        case .passed: return .green
        case .failing: return .red
        case .unknown: return .yellow
        case .unsupported: return .gray
        }
    }
}

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
                .frame(width: 70, alignment: .leading)
            Text(value)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}
```

```swift
// Sources/QDiskApp/Views/SMARTAttributeTable.swift
import SwiftUI
import SMARTCore

struct SMARTAttributeTable: View {
    let attributes: [SMARTAttribute]
    let showRawValues: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Table header
            HStack(spacing: 0) {
                Text("ID").frame(width: 40, alignment: .leading)
                Text("Name").frame(maxWidth: .infinity, alignment: .leading)
                Text("Current").frame(width: 60, alignment: .trailing)
                Text("Worst").frame(width: 60, alignment: .trailing)
                Text("Thresh").frame(width: 60, alignment: .trailing)
                if showRawValues {
                    Text("Raw Value").frame(width: 180, alignment: .trailing)
                } else {
                    Text("Status").frame(width: 80, alignment: .trailing)
                }
            }
            .font(.caption)
            .foregroundColor(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))

            Divider().padding(.vertical, 4)

            // Table rows
            ForEach(attributes) { attr in
                AttributeRow(attr: attr, showRawValue: showRawValues)
                Divider().opacity(0.5)
            }
        }
    }
}

struct AttributeRow: View {
    let attr: SMARTAttribute
    let showRawValue: Bool

    var body: some View {
        HStack(spacing: 0) {
            Text(String(format: "%02d", attr.id))
                .frame(width: 40, alignment: .leading)
                .font(.caption.monospaced())
                .foregroundColor(.secondary)

            Text(attr.name)
                .frame(maxWidth: .infinity, alignment: .leading)
                .font(.callout)
                .lineLimit(1)

            Text("\(attr.current)")
                .frame(width: 60, alignment: .trailing)
                .font(.caption.monospaced())

            Text("\(attr.worst)")
                .frame(width: 60, alignment: .trailing)
                .font(.caption.monospaced())

            Text("\(attr.threshold)")
                .frame(width: 60, alignment: .trailing)
                .font(.caption.monospaced())

            if showRawValue {
                Text(attr.rawValueHex)
                    .frame(width: 180, alignment: .trailing)
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
            } else {
                statusBadge
                    .frame(width: 80, alignment: .trailing)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var statusBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusColor)
                .frame(width: 6, height: 6)
            Text(statusText)
                .font(.caption2)
                .foregroundColor(statusColor)
        }
    }

    private var statusColor: Color {
        switch attr.status {
        case .good: return .green
        case .warning: return .yellow
        case .critical: return .red
        case .unknown: return .gray
        }
    }

    private var statusText: String {
        switch attr.status {
        case .good: return "OK"
        case .warning: return "WARN"
        case .critical: return "CRIT"
        case .unknown: return "—"
        }
    }
}
```

**Step 1: Build entire project**

Command: `cd /Users/hexiguan/Project/QDisk && swift build`
Expected: Build succeeds — all modules compile.

---

## Final Verification

Command: `cd /Users/hexiguan/Project/QDisk && swift build && swift test`

Expected: All tests pass, build succeeds. The app binary is at `.build/debug/QDiskApp`.

---

## Execution Order Summary

| Order | Task | Dependencies |
|-------|------|-------------|
| 1 | Package.swift setup | none |
| 2 | Data Models (DiskInfo, SMARTAttribute, SMARTStatus) | Task 1 |
| 3 | SMARTAttributeNames database | Task 2 |
| 4 | SMARTService + ATACommand + NVMeCommand | Tasks 1-3 |
| 5 | SMARTViewModel | Task 1, Task 4 |
| 6 | SwiftUI Views + App entry point | Task 5 |
| | Final verification | All |

Tasks 2 and 3 can run in parallel (both depend on Task 1 but not on each other).
Tasks 5 and 6 are sequential (6 needs 5).
