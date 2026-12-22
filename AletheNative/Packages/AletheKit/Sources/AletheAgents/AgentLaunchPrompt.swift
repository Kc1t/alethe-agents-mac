public enum AgentLaunchPrompt {
    static let separator = "--"

    public static func isSupported(by kind: AgentKind) -> Bool { kind == .claude || kind == .codex }

    public static func arguments(_ message: String) -> [String] { [separator, message] }

    static func insertionIndex(in arguments: [String]) -> Int {
        arguments.firstIndex(of: separator) ?? arguments.endIndex
    }
}

extension AgentCommand {
    public var loggedCommand: String {
        guard let shellCommand else { return "login shell" }
        guard let prompt = shellCommand.range(of: " '\(AgentLaunchPrompt.separator)' ") else { return shellCommand }
        return shellCommand[..<prompt.lowerBound] + " [prompt]"
    }
}
