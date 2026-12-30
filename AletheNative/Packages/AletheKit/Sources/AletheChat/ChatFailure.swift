import Foundation

public enum ChatFailure: Hashable, Sendable {
    case exitCode(String)
    case notInstalled
    case maxTurns
    case processEnded
    case notRunning
    case failed
    case folderMissing
    case mcpConfig
    case session
    case codexThread
    case other(String)

    private static let known: [String: Self] = [
        "error_max_turns": .maxTurns, "process ended": .processEnded, "chat_not_running": .notRunning,
        "codex is not running": .notRunning, "process stopped": .notRunning, "failed": .failed,
        "folder_not_found": .folderMissing, "invalid session id": .session,
        "codex did not return a thread": .codexThread, "codex did not open the thread": .codexThread,
    ]

    public init(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let code = trimmed.wholeMatch(of: /exit code (-?\d+)/)?.output.1 {
            self = .exitCode(String(code))
        } else if let known = Self.known[trimmed] {
            self = known
        } else if trimmed.hasSuffix("_not_found") {
            self = .notInstalled
        } else if trimmed.hasPrefix("mcp config not found") {
            self = .mcpConfig
        } else {
            self = .other(raw)
        }
    }

    public static func needsSignIn(_ raw: String) -> Bool {
        raw.contains(#/(?:\/login)|not logged in|log in|authenticat|invalid api key|oauth token|unauthorized|401/#
            .ignoresCase())
    }

    public static func hitLimit(_ raw: String) -> Bool {
        raw.contains(/usage limit|rate limit|rate_limit|quota|limit reached|too many requests/.ignoresCase())
    }
}

public enum ChatLimit {
    public static let warnAt = 90.0

    public static func hit(_ conversation: ChatConversation) -> Bool {
        guard case .assistant(let reply) = conversation.messages.last, let error = reply.error else { return false }
        return ChatFailure.hitLimit(error)
    }

    public static func shows(_ conversation: ChatConversation, used: Double?) -> Bool {
        guard !conversation.messages.isEmpty else { return false }
        return hit(conversation) || (used ?? 0) >= warnAt
    }
}
