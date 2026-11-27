import XCTest

@testable import ClaudeHerder

final class GhosttyTests: XCTestCase {
    /// Ticking done just after closing the tab by hand: Herder still thinks it's open.
    func testClosingAnAlreadyExitedSessionIsQuiet() async throws {
        let exited = Process()
        exited.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try exited.run()
        exited.waitUntilExit()

        try await Ghostty.close(pid: exited.processIdentifier)
    }
}
