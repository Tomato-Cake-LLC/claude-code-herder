import XCTest

@testable import ClaudeHerder

final class TranscriptSearchTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("project"), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// Writes one transcript line whose JSON string holds `text` verbatim.
    private func transcript(_ id: String, _ text: String) throws {
        let line = #"{"type":"user","message":{"role":"user","content":"\#(text)"}}"# + "\n"
        try line.write(
            to: root.appendingPathComponent("project/\(id).jsonl"), atomically: true,
            encoding: .utf8)
    }

    private func search(_ query: String) async throws -> Set<String> {
        try await TranscriptSearch.sessionIDs(matching: query, in: root)
    }

    func testMatchesWordStartsButNotBase64() async throws {
        try transcript("plain", "Make an IAM user for Zane please")
        try transcript("prefix", "the claude-herder app")
        try transcript("first-line", #"first\nzane on a new line"#)
        try transcript("base64", "iVBORw0KGgoAAAAzaneQmCC+zane/zaneAAA")
        try transcript("inside", "lazaness")

        let zane = try await search("zane")
        let herd = try await search("HERD")

        XCTAssertEqual(zane, ["plain", "first-line"])
        XCTAssertEqual(herd, ["prefix"])
    }

    func testRegexCharactersAreLiteral() async throws {
        try transcript("dots", "run a.b now")
        try transcript("any", "run axb now")

        let hits = try await search("a.b")

        XCTAssertEqual(hits, ["dots"])
    }
}
