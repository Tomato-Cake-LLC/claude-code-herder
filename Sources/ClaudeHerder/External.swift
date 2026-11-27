import Foundation

struct CommandError: LocalizedError {
    let errorDescription: String?
}

/// Full-text search over transcripts by shelling out to ripgrep.
enum TranscriptSearch {
    /// Session IDs whose transcript (or subagent transcripts) contain every word of `query`.
    static func sessionIDs(matching query: String, in root: URL) async throws -> Set<String> {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let rg = try ripgrepURL()
        return try await withThrowingTaskGroup(of: Set<String>.self) { group in
            for word in words {
                group.addTask { try await filesMatching(word: word, rg: rg, root: root) }
            }
            var matches: Set<String>?
            for try await ids in group {
                matches = matches?.intersection(ids) ?? ids
            }
            return matches ?? []
        }
    }

    private static func filesMatching(word: String, rg: URL, root: URL) async throws -> Set<String> {
        let args = [
            "--files-with-matches", "--ignore-case", "--no-ignore", "--glob", "*.jsonl",
            "--regexp", wordStartPattern(word), root.path,
        ]
        let output = try await run(rg, args, okExitCodes: [0, 1])  // 1 = no matches
        let paths = output.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
        return Set(paths.map(sessionID(forTranscript:)))
    }

    /// `word` where a word starts, so "herd" finds "herder". Pasted images are base64 text, where
    /// short words turn up by chance, so letters, digits, `+` and `/` before it don't count.
    /// `\n` and `\t` do: they're JSON escapes for the whitespace before a line's first word.
    private static func wordStartPattern(_ word: String) -> String {
        let meta = Set(#"\.+*?()|[]{}^$#&-~"#)
        let literal = word.map { meta.contains($0) ? "\\\($0)" : String($0) }.joined()
        return #"(?:^|[^A-Za-z0-9+/\\]|\\[nt])"# + literal
    }

    /// Subagent transcripts live in `<uuid>/subagents/`; they belong to session `<uuid>`.
    private static func sessionID(forTranscript url: URL) -> String {
        let parent = url.deletingLastPathComponent()
        if parent.lastPathComponent == "subagents" {
            return parent.deletingLastPathComponent().lastPathComponent
        }
        return url.deletingPathExtension().lastPathComponent
    }

    private static func ripgrepURL() throws -> URL {
        // GUI apps don't inherit the shell PATH, so look in the usual install spots.
        let candidates = ["/opt/homebrew/bin/rg", "/usr/local/bin/rg", "/usr/bin/rg"]
        guard let path = candidates.first(where: FileManager.default.isExecutableFile) else {
            throw CommandError(errorDescription: "ripgrep not found; install it with `brew install ripgrep`")
        }
        return URL(fileURLWithPath: path)
    }
}

/// Opens and finds Claude sessions in Ghostty tabs, via Ghostty's AppleScript dictionary.
enum Ghostty {
    private static let script = """
        on run argv
            set dir to item 1 of argv
            set cmd to item 2 of argv
            tell application "Ghostty"
                activate
                set cfg to new surface configuration
                set initial working directory of cfg to dir
                set initial input of cfg to cmd & return
                if (count of windows) is 0 then
                    new window with configuration cfg
                else
                    new tab in front window with configuration cfg
                end if
            end tell
        end run
        """

    /// Finds the terminal whose foreground process is `pid` and focuses or closes it.
    private static let terminalScript = """
        on run argv
            set target to (item 1 of argv) as integer
            set action to item 2 of argv
            tell application "Ghostty"
                repeat with t in terminals
                    if (pid of t) is target then
                        if action is "close" then
                            close t
                        else
                            focus t
                            activate
                        end if
                        return "found"
                    end if
                end repeat
            end tell
            return "missing"
        end run
        """

    /// Brings forward the tab whose foreground process is `pid` (a running Claude session).
    static func focus(pid: Int32) async throws {
        guard try await runOnTerminal(pid: pid, action: "focus") else {
            throw notInGhostty(pid)
        }
    }

    /// Closes the tab running `pid` and waits for that Claude session to exit. A tab already
    /// closed by hand is fine: Herder only notices a few seconds later.
    static func close(pid: Int32) async throws {
        let found = try await runOnTerminal(pid: pid, action: "close")
        // The process outlives the tab by a few seconds (about 5 when measured).
        let deadline = Date.now.addingTimeInterval(15)
        while kill(pid, 0) == 0 {
            guard Date.now < deadline else {
                throw found
                    ? CommandError(errorDescription: "Closed its tab, but process \(pid) is still running.")
                    : notInGhostty(pid)
            }
            try await Task.sleep(for: .milliseconds(200))
        }
    }

    /// True if a Ghostty terminal had `pid` in the foreground.
    private static func runOnTerminal(pid: Int32, action: String) async throws -> Bool {
        let osascript = URL(fileURLWithPath: "/usr/bin/osascript")
        let result = try await run(osascript, ["-e", terminalScript, String(pid), action])
        return result.trimmingCharacters(in: .whitespacesAndNewlines) == "found"
    }

    private static func notInGhostty(_ pid: Int32) -> CommandError {
        CommandError(errorDescription: "This session is running, but not in a Ghostty tab (process \(pid)).")
    }

    static func resume(sessionID: String, in directory: String) async throws {
        try await newTab(in: directory, typing: "claude --resume \(sessionID)")
    }

    /// Opens a tab in `directory` and types `command` into its shell, then Return.
    static func newTab(in directory: String, typing command: String) async throws {
        let osascript = URL(fileURLWithPath: "/usr/bin/osascript")
        // argv keeps paths with quotes or spaces out of the script source.
        _ = try await run(osascript, ["-e", script, directory, command])
    }
}

/// The Fork git client, through the `fork` CLI it installs.
enum ForkApp {
    static func open(_ directory: String) async throws {
        // GUI apps don't inherit the shell PATH, so look where the CLI gets installed.
        let candidates = ["/opt/homebrew/bin/fork", "/usr/local/bin/fork"]
        guard let path = candidates.first(where: FileManager.default.isExecutableFile) else {
            throw CommandError(
                errorDescription: "The fork CLI isn't installed (Fork → Install Command Line Tools)")
        }
        _ = try await run(URL(fileURLWithPath: path), [directory])
    }
}

/// Runs a process off the main thread and returns its stdout.
func run(_ executable: URL, _ args: [String], okExitCodes: Set<Int32> = [0]) async throws
    -> String
{
    try await withCheckedThrowingContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = executable
            process.arguments = args
            let stdout = Pipe()
            let stderr = Pipe()
            process.standardOutput = stdout
            process.standardError = stderr
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
                return
            }
            // Drain stderr concurrently so a chatty process can't block on a full pipe.
            var errorData = Data()
            let errorReader = DispatchWorkItem {
                errorData = stderr.fileHandleForReading.readDataToEndOfFile()
            }
            DispatchQueue.global().async(execute: errorReader)
            let outData = stdout.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            errorReader.wait()
            guard okExitCodes.contains(process.terminationStatus) else {
                let message = String(decoding: errorData, as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(
                    throwing: CommandError(
                        errorDescription:
                            "\(executable.lastPathComponent) exited \(process.terminationStatus): \(message)"
                    ))
                return
            }
            continuation.resume(returning: String(decoding: outData, as: UTF8.self))
        }
    }
}
