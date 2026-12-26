import AletheFoundation
import Foundation

public struct ChatOrchestrationFold: Hashable, Sendable {
    public var checks: [String: Int] = [:]
    public var hidden: Set<String> = []

    public init() {}

    public func hides(_ block: ChatBlock) -> Bool {
        guard case .tool(let tool) = block else { return false }
        return hidden.contains(tool.id)
    }
}

public struct ChatDelegateStep: Hashable, Sendable {
    public var tool: ChatToolBlock
    public var checks: Int
}

public enum ChatOrchestration {
    public static let delegate = "delegate"
    public static let offerChat = "offer_chat"
    static let prefixes = ["mcp__alethe__alethe_", "alethe.alethe_"]
    static let folded: Set<String> = ["check", "status"]
    static let runPattern = #""runId"\s*:\s*"[^"]+""#

    public static func action(_ toolName: String) -> String? {
        guard let prefix = prefixes.first(where: { toolName.hasPrefix($0) }) else { return nil }
        let rest = toolName.dropFirst(prefix.count)
        guard !rest.isEmpty, rest.allSatisfy(isWordCharacter) else { return nil }
        return String(rest)
    }

    public static func firstLine(_ text: String, max: Int) -> String {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", omittingEmptySubsequences: false).first.map { String($0) } ?? ""
        return line.count > max ? String(line.prefix(max - 1)) + "…" : line
    }

    public static func fold(_ blocks: [ChatBlock]) -> ChatOrchestrationFold {
        var fold = ChatOrchestrationFold()
        var current: String?
        for tool in tools(blocks) {
            let kind = action(tool.name)
            if kind == delegate {
                current = tool.id
                fold.checks[tool.id] = 0
            } else if let current, let kind, folded.contains(kind), tool.isError != true {
                fold.hidden.insert(tool.id)
                fold.checks[current, default: 0] += 1
            }
        }
        return fold
    }

    public static func runID(in result: String?) -> String? {
        guard let result, let range = result.range(of: runPattern, options: .regularExpression) else { return nil }
        let match = result[range].dropLast()
        guard let quote = match.lastIndex(of: "\"") else { return nil }
        return String(match[match.index(after: quote)...])
    }

    public static func latestDelegate(in conversation: ChatConversation) -> ChatDelegateStep? {
        for message in conversation.messages.reversed() {
            guard case .assistant(let reply) = message else { continue }
            let found = tools(reply.blocks).last { action($0.name) == delegate && $0.isError != true }
            guard let found else { continue }
            return ChatDelegateStep(tool: found, checks: fold(reply.blocks).checks[found.id] ?? 0)
        }
        return nil
    }

    public static func prompt(before toolID: String, in conversation: ChatConversation) -> String {
        let messages = conversation.messages
        let index = messages.firstIndex { message in
            guard case .assistant(let reply) = message else { return false }
            return tools(reply.blocks).contains { $0.id == toolID }
        } ?? messages.count
        for message in messages[..<index].reversed() {
            if case .user(let prompt) = message { return prompt.text }
        }
        return ""
    }

    public static func tools(_ blocks: [ChatBlock]) -> [ChatToolBlock] {
        blocks.compactMap { block in
            guard case .tool(let tool) = block else { return nil }
            return tool
        }
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character == "_" || (character.isASCII && (character.isLetter || character.isNumber))
    }
}
