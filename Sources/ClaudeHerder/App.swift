import SwiftUI

@main
struct ClaudeHerderApp: App {
    /// Owns the menu bar icon and the session store it shares with the window.
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        // A single Window, not a WindowGroup, so Open Window brings back the one window.
        Window("Claude Code Herder", id: MainWindow.id) {
            MainWindow(appDelegate: appDelegate)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 860)
    }
}

private struct MainWindow: View {
    static let id = "main"
    let appDelegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ContentView(store: appDelegate.store, layout: .window)
            .frame(minWidth: 1000, minHeight: 500)
            .onAppear { appDelegate.openMainWindow = { openWindow(id: Self.id) } }
    }
}
