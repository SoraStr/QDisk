import Foundation

/// Health classification for an individual SMART attribute.
public enum AttrStatus: Equatable, Hashable, Sendable {
    case good
    case warning
    case critical
    case unknown

    /// Determine the health status by comparing the current/worst
    /// normalized values against the manufacturer-defined threshold.
    ///
    /// For `higherIsBetter` attributes (e.g. ATA where 100 = perfect),
    /// values **at or below** threshold are critical.
    /// For `lowerIsBetter` attributes (e.g. temperature, error counts),
    /// values **at or above** threshold are critical.
    ///
    /// When `threshold == 0`, no health evaluation is possible and
    /// `.unknown` is returned (informational attribute).
    public static func evaluate(
        current: UInt32,
        worst: UInt32,
        threshold: UInt32,
        higherIsBetter: Bool = true
    ) -> AttrStatus {
        guard threshold > 0 else {
            return .unknown
        }

        let isCritical: Bool
        let isWarning: Bool

        if higherIsBetter {
            // current ≤ threshold → failure imminent
            isCritical = current <= threshold
            let maxVal = max(current, worst)
            let margin = maxVal >= threshold ? maxVal - threshold : 0
            let nearThreshold = worst <= threshold &+ 10
            isWarning = !isCritical && (margin < 20 || nearThreshold)
        } else {
            // current ≥ threshold → too hot / too many errors
            isCritical = current >= threshold
            let minVal = min(current, worst)
            let margin = minVal <= threshold ? threshold - minVal : 0
            // Scale warning zone to threshold size: small threshold → narrow zone
            let warnZone = max(1, min(20, threshold / 5))
            let nearThreshold = (threshold >= 10) ? (worst >= threshold &- 10) : false
            // No warning zone for very small thresholds (e.g. error counts)
            isWarning = !isCritical && threshold >= 5
                     && (margin <= warnZone || nearThreshold)
        }

        if isCritical { return .critical }
        if isWarning  { return .warning }
        return .good
    }
}

/// Whether higher values mean healthier.
public enum AttrDirection: Equatable, Hashable, Sendable {
    case higherIsBetter
    case lowerIsBetter
}

/// A single SMART attribute as reported by the drive.
public struct SMARTAttribute: Identifiable, Equatable, Hashable, Sendable {
    /// Attribute identifier (e.g. 5 = Reallocated Sectors Count).
    public let id: UInt8
    /// Human-readable name.
    public let name: String
    /// Normalized current value.
    public let current: UInt32
    /// Worst-recorded normalized value.
    public let worst: UInt32
    /// Failure-imminent threshold (0 = informational only).
    public let threshold: UInt32
    /// Raw vendor value.
    public let rawValue: UInt64
    /// Whether higher values mean better health.
    public let direction: AttrDirection
    /// Derived health status.
    public let status: AttrStatus

    public init(
        id: UInt8,
        name: String,
        current: UInt32,
        worst: UInt32,
        threshold: UInt32,
        rawValue: UInt64,
        status: AttrStatus? = nil,
        direction: AttrDirection = .higherIsBetter
    ) {
        self.id = id
        self.name = name
        self.current = current
        self.worst = worst
        self.threshold = threshold
        self.rawValue = rawValue
        self.direction = direction
        self.status = status ?? AttrStatus.evaluate(
            current: current, worst: worst, threshold: threshold,
            higherIsBetter: direction == .higherIsBetter
        )
    }

    /// Hexadecimal representation of `rawValue`, zero-padded to 16 chars.
    public var rawValueHex: String {
        String(format: "%016llX", rawValue)
    }
}
