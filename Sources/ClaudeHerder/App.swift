import SwiftUI

@main
struct ClaudeHerderApp: App {
    /// Shared so done marks and open tabs agree between the window and the menu bar.
    @State private var store = SessionStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store, layout: .window)
                .frame(minWidth: 1000, minHeight: 500)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 860)

        MenuBarExtra {
            ContentView(store: store, layout: .menuBar)
                .frame(width: 540, height: 720)
        } label: {
            Image(nsImage: ClaudeSymbol.image(size: 16, template: true))
        }
        .menuBarExtraStyle(.window)
    }
}
