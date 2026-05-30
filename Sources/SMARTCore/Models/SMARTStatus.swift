import Foundation

public enum SMARTStatus: Equatable, Hashable, Sendable {
    case passed
    case failing
    case unknown
    case unsupported

    /// Map an IOKit SMART status string to the corresponding enum case.
    /// Matching is case-insensitive and supports multiple languages.
    public static func fromString(_ string: String) -> SMARTStatus {
        let normalized = string.lowercased().trimmingCharacters(in: .whitespaces)
        switch normalized {
        case "verified", "passed", "ok", "正常", "已验证", "已驗證", "検証済":
            return .passed
        case "failing", "about to fail", "pred fail", "故障":
            return .failing
        case "unsupported", "not supported", "不支持", "不支援", "非対応":
            return .unsupported
        default:
            return .unknown
        }
    }

    /// Human-readable label for the status.
    public var displayString: String {
        switch self {
        case .passed:       return L10n.statusPassed
        case .failing:      return L10n.statusFailing
        case .unknown:      return L10n.statusUnknown
        case .unsupported:  return L10n.statusUnsupported
        }
    }

    /// A color represented as an (r, g, b) tuple with each component in 0…1.
    /// Intended for use with SwiftUI `Color` / `NSColor` constructors.
    public var color: (Double, Double, Double) {
        switch self {
        case .passed:       return (0.20, 0.78, 0.35)  // green
        case .failing:      return (0.94, 0.23, 0.22)  // red
        case .unknown:      return (0.55, 0.55, 0.55)  // gray
        case .unsupported:  return (0.70, 0.70, 0.70)  // light gray
        }
    }
}
