import SwiftUI
import SMARTCore

struct DiskListView: View {
    @EnvironmentObject private var viewModel: SMARTViewModel

    var body: some View {
        Group {
            if viewModel.disks.isEmpty && !viewModel.isLoading {
                ContentUnavailableView(
                    L10n.noDisksFound,
                    systemImage: "opticaldisc",
                    description: Text(L10n.noStorageDevices)
                )
            } else {
                List(viewModel.diskTree, children: \.children, selection: $viewModel.selectedDisk) { node in
                    DiskRow(disk: node.disk, isPartition: node.isPartition)
                        .tag(node.disk)
                }
                .listStyle(.sidebar)
            }
        }
        .overlay {
            if viewModel.isLoading && viewModel.disks.isEmpty {
                ProgressView(L10n.scanningDisks)
            }
        }
    }
}

// MARK: - Disk Row

private struct DiskRow: View {
    let disk: DiskInfo
    var isPartition: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            healthDot
                .frame(width: isPartition ? 7 : 10, height: isPartition ? 7 : 10)

            VStack(alignment: .leading, spacing: isPartition ? 2 : 4) {
                HStack(spacing: 6) {
                    Text(disk.bsdName)
                        .font(isPartition ? .subheadline : .headline)
                        .lineLimit(1)

                    if !isPartition {
                        protocolBadge
                    }
                }

                if !disk.model.isEmpty && !isPartition {
                    Text(disk.model)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if isPartition {
                        Text(disk.formattedCapacity)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(disk.formattedCapacity)
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        if disk.smartCapable {
                            Text(disk.smartStatus.displayString)
                                .font(.caption2)
                                .foregroundStyle(statusColor)
                        } else {
                            Text(L10n.noSMART)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(.vertical, isPartition ? 1 : 4)
    }

    // MARK: - Health Dot

    private var healthDot: some View {
        Circle()
            .fill(statusColor)
    }

    // MARK: - Protocol Badge

    private var protocolBadge: some View {
        Text(disk.deviceProtocol)
            .font(.caption2)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(protocolBadgeColor.opacity(0.15))
            .foregroundStyle(protocolBadgeColor)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private var protocolBadgeColor: Color {
        let proto = disk.deviceProtocol.uppercased()
        if proto.contains("NVME") {
            return .orange
        } else if proto.contains("SATA") {
            return .blue
        } else if proto.contains("USB") {
            return .teal
        } else if proto.contains("ATA") {
            return .indigo
        }
        return .gray
    }

    // MARK: - Status Color

    private var statusColor: Color {
        switch disk.smartStatus {
        case .passed:       return .green
        case .failing:      return .red
        case .unknown:      return .yellow
        case .unsupported:  return .gray
        }
    }
}
