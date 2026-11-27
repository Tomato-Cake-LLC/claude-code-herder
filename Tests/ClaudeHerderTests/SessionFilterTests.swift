import XCTest

@testable import ClaudeHerder

final class SessionFilterTests: XCTestCase {
    private let old = Session(
        id: "old", cwd: "/x", gitBranch: nil, title: "old", recap: nil, firstPrompt: nil,
        firstAt: .now.addingTimeInterval(-90 * 86_400), lastAt: .now.addingTimeInterval(-80 * 86_400),
        messageCount: 1, costUSD: nil)

    private func filter(search: Set<String>?, liveCowsOnly: Bool = false) -> SessionFilter {
        SessionFilter(
            showDone: false, liveCowsOnly: liveCowsOnly, period: Period(), searchMatches: search)
    }

    func testSearchFindsDoneAndOldSessions() {
        XCTAssertFalse(filter(search: nil).isVisible(old, isDone: true, folder: .present))
        XCTAssertTrue(filter(search: ["old"]).isVisible(old, isDone: true, folder: .present))
        XCTAssertFalse(filter(search: ["other"]).isVisible(old, isDone: true, folder: .present))
    }

    func testSearchKeepsTheActiveCowFilter() {
        let active = filter(search: ["old"], liveCowsOnly: true)
        XCTAssertFalse(active.isVisible(old, isDone: false, folder: .present))
        XCTAssertTrue(active.isVisible(old, isDone: false, folder: .liveCow))
    }
}
