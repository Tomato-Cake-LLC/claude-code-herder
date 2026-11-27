import AppKit
import SwiftUI

/// The menu bar icon: left-click shows the sessions popover, right-click a menu.
/// AppKit because SwiftUI's MenuBarExtra can't tell the two clicks apart.
@MainActor
final class StatusItemController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let menu = NSMenu()
    private let openWindow: () -> Void

    init(store: SessionStore, openWindow: @escaping () -> Void) {
        self.openWindow = openWindow
        super.init()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 540, height: 720)
        popover.contentViewController = NSHostingController(
            rootView: ContentView(store: store, layout: .menuBar))
        let open = NSMenuItem(
            title: "Open Window", action: #selector(openWindowClicked), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())
        menu.addItem(
            NSMenuItem(
                title: "Quit Claude Herder", action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"))

        guard let button = statusItem.button else {
            fatalError("NSStatusItem has no button")
        }
        button.image = ClaudeSymbol.image(size: 16, template: true)
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func openWindowClicked() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow()
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            popover.performClose(nil)
            // A status item only pops a menu it owns, so lend it the menu for this one click.
            statusItem.menu = menu
            sender.performClick(nil)
            statusItem.menu = nil
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            // Without activating, the search field can't take typing while another app is in front.
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        }
    }
}

/// Shows the Dock icon only while a real window is open, so with just the menu bar icon
/// the app stays out of the Dock and the app switcher.
@MainActor
final class DockPresence {
    private var observers: [NSObjectProtocol] = []

    init(center: NotificationCenter = .default) {
        observers.append(
            center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) {
                note in
                let closing = note.object as? NSWindow
                MainActor.assumeIsolated { Self.update(closing: closing) }
            })
        observers.append(
            center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) {
                _ in
                MainActor.assumeIsolated { Self.update(closing: nil) }
            })
    }

    private static func update(closing: NSWindow?) {
        // Popovers and menus live in untitled windows; only titled ones count as app windows.
        let hasWindow = NSApp.windows.contains { window in
            window !== closing && window.isVisible && window.styleMask.contains(.titled)
        }
        NSApp.setActivationPolicy(hasWindow ? .regular : .accessory)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor let store = SessionStore()
    @MainActor private var statusItem: StatusItemController?
    @MainActor private var dockPresence: DockPresence?
    /// SwiftUI only hands out `openWindow` inside a view, so the window passes it here.
    @MainActor var openMainWindow: (() -> Void)?

    @MainActor func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = StatusItemController(store: store) { [weak self] in
            guard let open = self?.openMainWindow else {
                fatalError("the main window never registered openWindow")
            }
            open()
        }
        dockPresence = DockPresence()
    }

    /// Closing the window leaves the menu bar icon running.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
