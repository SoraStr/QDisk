import SwiftUI

@main
struct QDiskApp: App {
    @StateObject private var viewModel = SMARTViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 900, minHeight: 600)
                .environmentObject(viewModel)
                .onAppear {
                    viewModel.refresh()
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {}

            CommandGroup(before: .sidebar) {
                Button("Refresh") {
                    viewModel.refresh()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}
