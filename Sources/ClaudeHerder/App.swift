import SwiftUI

@main
struct ClaudeHerderApp: App {
    /// Owns the menu bar icon and the session store it shares with the window.
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        WindowGroup {
            ContentView(store: appDelegate.store, layout: .window)
                .frame(minWidth: 1000, minHeight: 500)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 860)
    }
}
