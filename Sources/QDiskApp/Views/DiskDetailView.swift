import SwiftUI
import SMARTCore

struct DiskDetailView: View {
    let disk: DiskInfo

    @EnvironmentObject private var viewModel: SMARTViewModel
    @State private var showRawValues = false

    private var isLoadingAttributes: Bool {
        viewModel.loadingDisk == disk.bsdName
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection
                Divider()
                HealthOverviewView(disk: disk)
                Divider()
                smartSection
            }
            .padding()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(disk.bsdName)
                    .font(.largeTitle)
                    .bold()

                Text(disk.model)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                protocolBadge(disk.deviceProtocol)
                locationBadge
            }
        }
    }

    private func protocolBadge(_ proto: String) -> some View {
        Text(proto)
            .font(.callout)
            .fontWeight(.medium)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(proto.uppercased().contains("NVME") ? Color.orange.opacity(0.15) :
                        proto.uppercased().contains("SATA") ? Color.blue.opacity(0.15) : Color.gray.opacity(0.15))
            .foregroundStyle(proto.uppercased().contains("NVME") ? .orange :
                             proto.uppercased().contains("SATA") ? .blue : .gray)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var locationBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: disk.isInternal ? "cpu" : "externaldrive")
            Text(disk.isInternal ? L10n.internalDisk : L10n.externalDisk)
        }
        .font(.callout)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    // MARK: - SMART Section

    private var smartSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.smartAttributes)
                    .font(.headline)

                Spacer()

                if !disk.attributes.isEmpty {
                    Toggle(L10n.showRawValues, isOn: $showRawValues)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }

            if isLoadingAttributes {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(L10n.loadingSMART)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 30)
            } else if !disk.smartCapable {
                notSupportedMessage
            } else if disk.attributes.isEmpty {
                loadAttributesButton
            } else {
                SMARTAttributeTable(
                    attributes: disk.attributes,
                    showRawValues: showRawValues
                )
            }
        }
    }

    private var notSupportedMessage: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.orange)
            Text(L10n.smartNotSupported)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 20)
    }

    private var loadAttributesButton: some View {
        Button {
            viewModel.selectDisk(disk)
        } label: {
            Label(L10n.loadSMARTAttributes, systemImage: "arrow.down.doc")
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 16)
    }
}
