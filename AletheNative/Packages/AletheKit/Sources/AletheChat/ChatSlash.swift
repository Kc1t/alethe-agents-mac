import Foundation

public struct ChatSlashCall: Hashable, Sendable {
    public var name: String
    public var value: String
}

public enum ChatSlash {
    public static let terminalOnly: Set<String> = [
        "doctor", "color", "focus", "exit", "status", "logout", "memory", "hooks", "theme", "terminal-setup", "ide",
        "release-notes", "privacy-settings", "diff", "copy", "branch", "btw", "plugin", "tasks", "bashes", "feedback",
        "statusline", "vim",
    ]

    public static let sessionInTerminal: Set<String> = ["status", "diff", "branch", "btw", "tasks", "bashes"]

    public static func query(_ text: String) -> String? {
        guard text.hasPrefix("/"), !text.contains(where: \.isWhitespace) else { return nil }
        return String(text.dropFirst())
    }

    public static func argument(_ text: String) -> ChatSlashCall? {
        guard text.hasPrefix("/"), !text.contains("\n"), let space = text.firstIndex(of: " ") else { return nil }
        let name = String(text[text.index(after: text.startIndex)..<space])
        guard !name.isEmpty, !name.contains(where: \.isWhitespace) else { return nil }
        return ChatSlashCall(name: name, value: String(text[text.index(after: space)...]))
    }

    public static func call(_ text: String) -> ChatSlashCall? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("/") else { return nil }
        let body = trimmed.dropFirst()
        let name = body.prefix { !$0.isWhitespace }
        guard !name.isEmpty else { return nil }
        let value = body.dropFirst(name.count).trimmingCharacters(in: .whitespacesAndNewlines)
        return ChatSlashCall(name: String(name), value: value)
    }

    public static func match<Item>(_ items: [Item], _ query: String, names: (Item) -> [String]) -> [Item] {
        let needle = query.lowercased()
        let lowered = items.map { item in names(item).map { $0.lowercased() } }
        let starts = lowered.indices.filter { lowered[$0].contains { $0.hasPrefix(needle) } }
        let contains = lowered.indices.filter { index in
            !starts.contains(index) && lowered[index].contains { $0.contains(needle) }
        }
        return (starts + contains).map { items[$0] }
    }

    public static func find<Item>(_ items: [Item], _ name: String, names: (Item) -> [String]) -> Item? {
        let needle = name.lowercased()
        return items.first { item in names(item).contains { $0.lowercased() == needle } }
    }

    public static func agentCommands(_ commands: [ChatCatalogCommand], local: Set<String>,
                                     terminal: Bool) -> [ChatCatalogCommand] {
        commands.filter { command in
            !local.contains(command.name) && !command.name.hasPrefix("_")
                && (terminal || !terminalOnly.contains(command.name))
        }
    }

    public static func terminalInput(_ name: String, _ value: String) -> String {
        let typed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? "/\(name)" : "/\(name) \(typed)"
    }
}
