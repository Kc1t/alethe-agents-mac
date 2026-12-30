import AletheChat
import Foundation

enum ChatErrorText {
    private static var names: [ChatFailure: String.LocalizationValue] {
        [
            .maxTurns: "chat.error.maxTurns", .processEnded: "chat.error.processEnded",
            .notRunning: "chat.error.notRunning", .failed: "chat.error.failed",
            .folderMissing: "chat.error.folderMissing", .mcpConfig: "chat.error.mcpConfig",
            .session: "chat.error.session", .codexThread: "chat.error.codexThread",
        ]
    }

    static func text(_ raw: String, agent: ChatAgent) -> String {
        let failure = ChatFailure(raw)
        if let name = names[failure] { return String(localized: name) }
        if case .exitCode(let code) = failure { return format("chat.error.exitCode", code) }
        return failure == .notInstalled ? format("chat.error.notInstalled", ChatText.name(agent)) : raw
    }
}
