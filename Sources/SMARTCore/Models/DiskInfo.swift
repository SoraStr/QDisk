import Foundation

/// Top-level representation of a physical or logical disk discovered
/// through IOKit / DiskArbitration.
public struct DiskInfo: Identifiable, Equatable, Hashable, Sendable {

    // MARK: - Stored properties

    /// BSD device node name (e.g. `disk0`, `disk1s2`).
    public let bsdName: String
    /// Model string reported by the drive or controller.
    public let model: String
    /// Serial number, if available.
    public let serial: String
    /// Total capacity in bytes.
    public let capacity: Int64
    /// Device protocol (`ATA`, `SATA`, `NVMe`, `USB`, …).
    public let deviceProtocol: String
    /// Whether the drive is inside the machine chassis.
    public let isInternal: Bool
    /// Whether the drive advertises SMART support.
    public let smartCapable: Bool
    /// Overall SMART health status.
    public let smartStatus: SMARTStatus
    /// Collected SMART attributes (empty when unsupported or unavailable).
    public var attributes: [SMARTAttribute]

    // MARK: - Identifiable

    public var id: String { bsdName }

    // MARK: - Init

    public init(
        bsdName: String,
        model: String = "",
        serial: String = "",
        capacity: Int64 = 0,
        deviceProtocol: String = "",
        isInternal: Bool = false,
        smartCapable: Bool = false,
        smartStatus: SMARTStatus = .unknown,
        attributes: [SMARTAttribute] = []
    ) {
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

    // MARK: - Computed helpers

    /// Human-readable capacity string that automatically picks the
    /// most appropriate unit (B / KB / MB / GB / TB).
    public var formattedCapacity: String {
        let bytes = Double(capacity)
        guard bytes > 0 else { return "0 B" }

        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = bytes
        var unitIndex = 0
        while value >= 1_000, unitIndex < units.count - 1 {
            value /= 1_000
            unitIndex += 1
        }

        // Use one decimal for non-byte units.
        if unitIndex == 0 {
            return "\(Int(value)) B"
        }
        return String(format: "%.1f %@", value, units[unitIndex])
    }
}
