import AppKit
import XCTest

@testable import ClaudeHerder

@MainActor
final class DockPresenceTests: XCTestCase {
    private func window(_ style: NSWindow.StyleMask) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: style,
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    func testDockIconOnlyWhileATitledWindowIsOpen() {
        let app = NSApplication.shared
        let presence = DockPresence()
        let main = window([.titled, .closable])
        // Stands in for the popover, which keeps an untitled window around.
        let popover = window([.borderless])
        popover.orderFront(nil)

        main.orderFront(nil)
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: main)
        XCTAssertEqual(app.activationPolicy(), .regular)

        main.close()
        XCTAssertEqual(app.activationPolicy(), .accessory)

        popover.close()
        withExtendedLifetime(presence) {}
    }
}
