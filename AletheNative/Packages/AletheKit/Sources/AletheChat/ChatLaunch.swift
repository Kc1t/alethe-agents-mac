import Foundation

public struct ChatBrowserAccess: RawRepresentable, Hashable, Sendable {
    public static let off = ChatBrowserAccess(rawValue: "off")
    public static let chrome = ChatBrowserAccess(rawValue: "chrome")

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

public struct ChatLaunchOptions: Hashable, Sendable {
    public var agent: ChatAgent
    public var directory: String
    public var model: String?
    public var permissionMode: ChatPermissionMode
    public var resumeSessionId: String?
    public var resumeAt: String?
    public var effort: String?
    public var mcpConfigs: [String] = []
    public var codexConfig: [String] = []
    public var settingsPath: String?
    public var browser: ChatBrowserAccess = .off

    public init(conversation: ChatConversation) {
        let isCodex = conversation.agent == .codex
        agent = conversation.agent
        directory = conversation.cwd
        model = conversation.model.isEmpty ? nil : conversation.model
        permissionMode = conversation.permissionMode
        resumeSessionId = isCodex ? nil : conversation.sessionId
        resumeAt = isCodex ? nil : conversation.resumeAt
        effort = isCodex ? nil : conversation.effort
    }
}

public struct ChatLaunchError: Error, Hashable, Sendable, CustomStringConvertible {
    public let description: String

    init(_ description: String) {
        self.description = description
    }
}

public enum ChatLaunch {
    public static let codexArguments = ["app-server", "--stdio"]
    static let agents: Set<ChatAgent> = [.claude, .codex]
    static let permissionModes: Set<ChatPermissionMode> = [.standard, .acceptEdits, .plan, .bypassPermissions]
    static let effortLevels: Set<String> = ["none", "minimal", "low", "medium", "high", "xhigh", "max"]
    private static let claudeBase = [
        "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
        "--include-partial-messages", "--replay-user-messages", "--permission-prompt-tool", "stdio",
    ]
    private static let modelSymbols: Set<Character> = ["-", ".", "[", "]"]

    public static func arguments(for options: ChatLaunchOptions) throws(ChatLaunchError) -> [String] {
        try validateNames(options)
        try validateFiles(options)
        guard options.agent == .claude else { return options.codexConfig + codexArguments }
        return claudeArguments(options)
    }

    static func claudeArguments(_ options: ChatLaunchOptions) -> [String] {
        var arguments = claudeBase
        if options.browser == .chrome { arguments.append("--chrome") }
        arguments += ["--permission-mode", options.permissionMode.rawValue]
        if let model = filled(options.model) { arguments += ["--model", model] }
        if let session = filled(options.resumeSessionId) {
            arguments += ["--resume", session]
            if let message = filled(options.resumeAt) {
                arguments += ["--resume-session-at", message, "--fork-session"]
            }
        }
        if let effort = filled(options.effort) { arguments += ["--effort", effort] }
        for config in options.mcpConfigs { arguments += ["--mcp-config", config] }
        if let settings = filled(options.settingsPath) { arguments += ["--settings", settings] }
        return arguments
    }

    private static func validateNames(_ options: ChatLaunchOptions) throws(ChatLaunchError) {
        guard agents.contains(options.agent) else {
            throw ChatLaunchError("unknown chat agent: \(options.agent.rawValue)")
        }
        guard permissionModes.contains(options.permissionMode) else {
            throw ChatLaunchError("unknown permission mode: \(options.permissionMode.rawValue)")
        }
        if let effort = filled(options.effort), !effortLevels.contains(effort) {
            throw ChatLaunchError("unknown effort level: \(effort)")
        }
        if let model = options.model, !model.allSatisfy(isModelCharacter) {
            throw ChatLaunchError("invalid model name")
        }
        let sessions = [options.resumeSessionId, options.resumeAt].compactMap(\.self)
        guard sessions.allSatisfy(isSessionId) else { throw ChatLaunchError("invalid session id") }
    }

    private static func validateFiles(_ options: ChatLaunchOptions) throws(ChatLaunchError) {
        let files = FileManager.default
        if let missing = options.mcpConfigs.first(where: { !isFile($0, files) }) {
            throw ChatLaunchError("mcp config not found: \(missing)")
        }
        if let settings = filled(options.settingsPath), !isFile(settings, files) {
            throw ChatLaunchError("settings file not found: \(settings)")
        }
        var isDirectory: ObjCBool = false
        guard files.fileExists(atPath: options.directory, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ChatLaunchError("folder_not_found")
        }
    }

    private static func isFile(_ path: String, _ files: FileManager) -> Bool {
        var isDirectory: ObjCBool = false
        return files.fileExists(atPath: path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }

    private static func isModelCharacter(_ character: Character) -> Bool {
        (character.isASCII && (character.isLetter || character.isNumber)) || modelSymbols.contains(character)
    }

    private static func isSessionId(_ value: String) -> Bool {
        value.allSatisfy { ($0.isASCII && $0.isHexDigit) || $0 == "-" }
    }

    private static func filled(_ value: String?) -> String? {
        value.flatMap { $0.isEmpty ? nil : $0 }
    }
}
