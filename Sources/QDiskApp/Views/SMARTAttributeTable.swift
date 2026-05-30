import SwiftUI
import SMARTCore

struct SMARTAttributeTable: View {
    let attributes: [SMARTAttribute]
    let showRawValues: Bool

    var body: some View {
        VStack(spacing: 0) {
            tableHeader
            Divider()

            ForEach(Array(attributes.enumerated()), id: \.element.id) { index, attr in
                AttributeRow(attribute: attr, showRawValue: showRawValues)
                    .background(index.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.03))

                if index < attributes.count - 1 {
                    Divider()
                        .padding(.leading, 16)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.primary.opacity(0.1))
        )
    }

    // MARK: - Table Header

    private var tableHeader: some View {
        HStack(spacing: 0) {
            Text(L10n.idHeader)
                .frame(width: 32, alignment: .leading)
            Text(L10n.nameHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(L10n.curHeader)
                .frame(width: 72, alignment: .trailing)
            Text(L10n.worstHeader)
                .frame(width: 72, alignment: .trailing)
            Text(L10n.threshHeader)
                .frame(width: 72, alignment: .trailing)

            if showRawValues {
                Text(L10n.rawValueHeader)
                    .frame(width: 140, alignment: .trailing)
            } else {
                Text(L10n.statusHeader)
                    .frame(width: 72, alignment: .trailing)
            }
        }
        .font(.caption)
        .fontWeight(.semibold)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.05))
    }
}

// MARK: - Attribute Row

private struct AttributeRow: View {
    let attribute: SMARTAttribute
    let showRawValue: Bool

    var body: some View {
        HStack(spacing: 0) {
            Text(String(attribute.id))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .frame(width: 32, alignment: .leading)

            Text(attribute.name)
                .font(.caption)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(formatNumber(attribute.current))
                .font(.caption.monospacedDigit())
                .minimumScaleFactor(0.7)
                .frame(width: 72, alignment: .trailing)

            Text(formatNumber(attribute.worst))
                .font(.caption.monospacedDigit())
                .minimumScaleFactor(0.7)
                .frame(width: 72, alignment: .trailing)

            Text(formatNumber(attribute.threshold))
                .font(.caption.monospacedDigit())
                .minimumScaleFactor(0.7)
                .frame(width: 72, alignment: .trailing)

            if showRawValue {
                Text(attribute.rawValueHex)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.7)
                    .frame(width: 140, alignment: .trailing)
            } else {
                statusBadge
                    .frame(width: 72, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    // MARK: - Status Badge

    private var statusBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 7, height: 7)

            Text(statusLabel)
                .font(.caption2)
                .foregroundStyle(statusDotColor)
        }
    }

    private var statusDotColor: Color {
        switch attribute.status {
        case .good:     return .green
        case .warning:  return .yellow
        case .critical: return .red
        case .unknown:  return .gray
        }
    }

    private var statusLabel: String {
        switch attribute.status {
        case .good:     return L10n.statusOK
        case .warning:  return L10n.statusWarn
        case .critical: return L10n.statusFail
        case .unknown:  return L10n.statusDash
        }
    }

    /// Format a UInt32 with locale-aware thousands separators.
    /// Falls back to plain string if the number fits within 5 digits.
    private func formatNumber(_ value: UInt32) -> String {
        if value < 10000 { return String(value) }
        let fmt = NumberFormatter()
        fmt.numberStyle = .decimal
        fmt.groupingSeparator = ","
        return fmt.string(from: NSNumber(value: value)) ?? String(value)
    }
}
