import SwiftUI
import SMARTCore

struct ContentView: View {
    @EnvironmentObject private var viewModel: SMARTViewModel

    var body: some View {
        NavigationSplitView {
            DiskListView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            if let disk = viewModel.selectedDisk {
                DiskDetailView(disk: disk)
            } else {
                EmptyStateView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    viewModel.refresh()
                } label: {
                    Label(L10n.refresh, systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.isLoading)
            }
        }
        .navigationTitle(L10n.appName)
    }
}

// MARK: - Empty State

private struct EmptyStateView: View {
    @EnvironmentObject private var viewModel: SMARTViewModel

    var body: some View {
        VStack(spacing: 16) {
            if viewModel.isLoading {
                ProgressView()
                    .scaleEffect(1.5)
                    .padding(.bottom, 8)

                Text(L10n.scanningDisks)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                Image(systemName: "opticaldisc")
                    .font(.system(size: 48))
                    .foregroundStyle(.tertiary)

                Text(L10n.selectDisk)
                    .font(.title2)
                    .foregroundStyle(.secondary)

                Text(L10n.noStorageDevices)
                    .font(.body)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
