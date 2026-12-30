import Foundation

public struct ChatSessionEnvironment: Sendable {
    public static let defaultIdleStop: Duration = .seconds(180)
    public static let defaultBatchWindow: Duration = .milliseconds(16)
    public static let defaultImageLimit = 5 * 1_024 * 1_024

    public var program: @Sendable (ChatAgent) -> ChatProgram?
    public var now: @Sendable () -> Double
    public var idleStop = Self.defaultIdleStop
    public var batchWindow = Self.defaultBatchWindow
    public var imageLimit = Self.defaultImageLimit
    public var browser = ChatBrowserAccess.off
    public var shell: @Sendable () async -> ChatProgram? = { ChatShellJob.defaultShell() }
    public var shellTimeout = ChatShellJob.timeout
    public var skills: @Sendable () async -> [ChatSkill] = { [] }
    public var tools: @Sendable (ChatConversation) async -> ChatToolLaunch = { _ in ChatToolLaunch() }

    public init(program: @escaping @Sendable (ChatAgent) -> ChatProgram?,
                now: @escaping @Sendable () -> Double = { (Date().timeIntervalSince1970 * 1_000).rounded() }) {
        self.program = program
        self.now = now
    }
}
