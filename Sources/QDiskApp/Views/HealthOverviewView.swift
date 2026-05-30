import SwiftUI
import SMARTCore

struct HealthOverviewView: View {
    let disk: DiskInfo

    var body: some View {
        HStack(spacing: 28) {
            statusRing

            VStack(alignment: .leading, spacing: 8) {
                infoRow(label: L10n.model, value: disk.model)
                infoRow(label: L10n.serial, value: disk.serial.isEmpty ? "—" : disk.serial)
                infoRow(label: L10n.capacity, value: disk.formattedCapacity)
                infoRow(label: L10n.deviceProtocol, value: disk.deviceProtocol)

                if let temp = temperatureAttribute {
                    infoRow(label: L10n.temperature, value: temp)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.primary.quinary)
        )
    }

    // MARK: - Status Ring

    private var statusRing: some View {
        ZStack {
            Circle()
                .stroke(
                    statusColor.opacity(0.2),
                    lineWidth: 10
                )
                .frame(width: 72, height: 72)

            Circle()
                .trim(from: 0, to: ringProgress)
                .stroke(
                    statusColor,
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: 72, height: 72)

            Text(disk.smartStatus.displayString)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(statusColor)
        }
    }

    /// Progress value for the status ring (0…1).
    private var ringProgress: Double {
        switch disk.smartStatus {
        case .passed:       return 1.0
        case .failing:      return 0.25
        case .unknown:      return 0.6
        case .unsupported:  return 0.0
        }
    }

    private var statusColor: Color {
        let (r, g, b) = disk.smartStatus.color
        return Color(red: r, green: g, blue: b)
    }

    // MARK: - Info Row

    private func infoRow(label: String, value: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 80, alignment: .leading)

            Text(value)
                .font(.callout)
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }

    // MARK: - Temperature

    /// Finds a temperature attribute in the SMART attributes array.
    /// Common attribute IDs: 194 (Temperature Celsius), 190 (Airflow Temperature).
    private var temperatureAttribute: String? {
        let tempIDs: Set<UInt8> = [194, 190]
        guard let attr = disk.attributes.first(where: { tempIDs.contains($0.id) }) else {
            return nil
        }
        return "\(attr.rawValue) °C"
    }
}
