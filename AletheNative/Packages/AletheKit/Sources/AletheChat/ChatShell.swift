import Foundation

public enum ChatShell {
    public static let prefix = "!"
    public static let errorCodes: Set<String> = ["directory_not_found", "command_too_long", "empty_command"]
    static let contextRunLimit = 5
    static let contextOutputLimit = 8_000
    private static let minimumFence = 3

    public static func inShellMode(_ text: String) -> Bool {
        text.drop(while: \.isWhitespace).hasPrefix(prefix)
    }

    public static func isShellInput(_ text: String) -> Bool {
        inShellMode(text) && !command(of: text).isEmpty
    }

    public static func command(of text: String) -> String {
        String(text.drop(while: \.isWhitespace).dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func run(of result: ChatShellResult) -> ChatShellRun {
        let status: ChatShellStatus = result.cancelled ? .cancelled
            : result.timedOut ? .timedOut
            : result.exitCode == 0 ? .done : .failed
        var run = ChatShellRun(status: status)
        run.exitCode = result.exitCode
        run.output = result.output.isEmpty ? nil : result.output
        run.truncated = result.truncated ? true : nil
        run.durationMs = result.durationMs
        return run
    }

    public static func settledStatus(_ run: ChatShellRun, running: Bool) -> ChatShellStatus {
        run.status == .running && !running ? .cancelled : run.status
    }

    public static func runsBefore(_ messages: [ChatMessage], beforeId: String?) -> [ChatUserMessage] {
        let end = beforeId.flatMap { id in messages.firstIndex { $0.id == id } } ?? messages.count
        var runs: [ChatUserMessage] = []
        for message in messages[..<end].reversed() {
            guard case .user(let user) = message, user.shell != nil else { break }
            runs.insert(user, at: 0)
        }
        return runs
    }

    public static func runText(_ message: ChatUserMessage, outputLimit: Int = .max) -> String {
        let output = message.shell?.output ?? ""
        let clipped = output.count > outputLimit ? "…\n" + String(output.suffix(outputLimit)) : output
        let body = ["$ " + command(of: message.text), clipped].filter { !$0.isEmpty }.joined(separator: "\n")
        let fence = fence(for: body)
        let cut = message.shell?.truncated == true || clipped != output ? ", earlier output cut" : ""
        let ending = message.shell.map(outcome) ?? "exit code unknown"
        return "\(fence)\n\(body)\n\(fence)\n(\(ending)\(cut))"
    }

    public static func userMessageText(_ message: ChatUserMessage) -> String {
        message.shell == nil ? message.text : runText(message, outputLimit: contextOutputLimit)
    }

    public static func withContext(_ prompt: String, runs: [ChatUserMessage]) -> String {
        guard !runs.isEmpty else { return prompt }
        let carried = Array(runs.suffix(contextRunLimit))
        let intro = runs.count > carried.count
            ? "Before this message I ran \(runs.count) commands in this folder; the last \(carried.count):"
            : "Before this message I ran these commands in this folder:"
        let blocks = carried.map { runText($0, outputLimit: contextOutputLimit) }
        return ([intro] + blocks + ["---", prompt]).joined(separator: "\n\n")
    }

    static func fence(for text: String) -> String {
        var longest = 0
        var current = 0
        for character in text {
            current = character == "`" ? current + 1 : 0
            longest = max(longest, current)
        }
        return String(repeating: "`", count: max(minimumFence, longest + 1))
    }

    private static func outcome(_ run: ChatShellRun) -> String {
        let status = settledStatus(run, running: false)
        if status == .done { return "exit code 0" }
        if status == .timedOut { return "stopped: it ran too long" }
        if status == .cancelled { return "stopped by the user" }
        if let error = run.error, !error.isEmpty { return "could not run: \(error)" }
        return "exit code \(run.exitCode.map(String.init) ?? "unknown")"
    }
}
