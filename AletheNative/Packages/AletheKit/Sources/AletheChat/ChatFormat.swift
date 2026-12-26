import Foundation

public enum ChatFormat {
    static let handoffLimit = 12_000
    static let handoffReplyLimit = 1_500
    static let titleLimit = 60
    static let toolTargetLimit = 120

    public static func titleFromPrompt(_ text: String) -> String {
        let unified = text.replacingOccurrences(of: "\r\n", with: "\n")
        let line = unified.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        guard line.count > titleLimit else { return line }
        return String(line.prefix(titleLimit - 1)).trimmingTrailingSpaces + "…"
    }

    public static func modelLabel(_ model: String?) -> String {
        guard let model, !model.isEmpty else { return "" }
        guard let match = model.firstMatch(of: /claude-(opus|sonnet|haiku|fable)-(\d+)(?:-(\d+))?/.ignoresCase()) else {
            return model.prefix(1).uppercased() + model.dropFirst()
        }
        let family = match.1.prefix(1).uppercased() + match.1.dropFirst().lowercased()
        let minor = match.3.flatMap { $0.count <= 2 ? ".\($0)" : nil } ?? ""
        return "\(family) \(match.2)\(minor)"
    }

    public static func conversationMarkdown(_ conversation: ChatConversation, user: String, agent: String) -> String {
        var lines = ["# \(conversation.title)", "", "`\(conversation.cwd)`"]
        for message in conversation.messages {
            lines.append("")
            if case .user(let prompt) = message {
                let files = (prompt.attachments ?? []).map { "- \($0.path)" }
                lines += ["## \(user)", "", ChatShell.userMessageText(prompt)] + files
            } else if case .assistant(let reply) = message {
                lines.append("## \(agent)")
                lines += reply.blocks.flatMap(markdownLines)
                if let error = reply.error { lines += ["", "> \(error)"] }
            }
        }
        return lines.joined(separator: "\n").trimmingTrailingWhitespace + "\n"
    }

    public static func handoffContext(_ conversation: ChatConversation, agent: String) -> String {
        let entries = conversation.messages.compactMap(handoffEntry)
        var kept: [String] = []
        var size = 0
        for entry in entries.reversed() {
            if size + entry.count > handoffLimit, !kept.isEmpty { break }
            kept.insert(entry, at: 0)
            size += entry.count
        }
        let header = [
            "This conversation continues one started with \(agent) in \(conversation.cwd).",
            kept.count < entries.count ? "Earlier messages were left out; the most recent ones follow." : "",
            "Use it as context and pick up where it left off.",
        ].filter { !$0.isEmpty }.joined(separator: " ")
        return "\(header)\n\n<previous_conversation>\n\(kept.joined(separator: "\n\n"))\n</previous_conversation>"
    }

    static func toolLine(_ tool: ChatToolBlock) -> String {
        let keys = ["command", "file_path", "pattern", "query", "description"]
        let target = keys.lazy.compactMap { tool.input[$0]?.stringValue }.first ?? ""
        let unified = target.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = unified.split(separator: "\n", omittingEmptySubsequences: false)
        let firstLine = String((lines.first ?? "")
            .prefix(toolTargetLimit))
        return tool.name + (firstLine.isEmpty ? "" : " \(firstLine)") + (tool.isError == true ? " (failed)" : "")
    }

    private static func markdownLines(_ block: ChatBlock) -> [String] {
        if case .text(let text) = block { return ["", text.text] }
        guard case .tool(let tool) = block else { return [] }
        return ["", "> \(toolLine(tool))"]
    }

    private static func handoffEntry(_ message: ChatMessage) -> String? {
        if case .user(let prompt) = message {
            return "User: \(ChatShell.userMessageText(prompt).trimmingCharacters(in: .whitespacesAndNewlines))"
        }
        guard case .assistant(let reply) = message else { return nil }
        let text = reply.blocks.compactMap { block -> String? in
            guard case .text(let part) = block else { return nil }
            return part.text.trimmingCharacters(in: .whitespacesAndNewlines)
        }.joined(separator: "\n\n")
        let tools = reply.blocks.compactMap { block -> String? in
            guard case .tool(let tool) = block else { return nil }
            return toolLine(tool)
        }
        let shortened = text.count > handoffReplyLimit ? String(text.prefix(handoffReplyLimit)) + "…" : text
        let parts = [
            tools.isEmpty ? "" : "[tools: \(tools.joined(separator: "; "))]",
            shortened,
            reply.error.map { "[error: \($0)]" } ?? "",
        ].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : "Assistant: \(parts.joined(separator: "\n"))"
    }
}

extension String {
    var trimmingTrailingSpaces: String {
        String(reversed().drop { $0 == " " || $0 == "\t" }.reversed())
    }

    var trimmingTrailingWhitespace: String {
        String(reversed().drop(while: \.isWhitespace).reversed())
    }
}
