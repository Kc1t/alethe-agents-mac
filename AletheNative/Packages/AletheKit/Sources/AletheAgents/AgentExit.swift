import Foundation

public enum AgentExitAction: Equatable, Sendable {
    case cliMissing
    case retryFresh
    case exitedImmediately
    case exited
}

public struct AgentExit: Equatable, Sendable {
    public static let commandNotFoundCode: Int32 = 127
    public static let resumableKinds: Set<AgentKind> = [.claude, .codex, .cursor, .opencode, .antigravity]

    public var kind: AgentKind
    public var resumed: Bool
    public var alreadyRetried: Bool
    public var elapsed: Duration
    public var code: Int32

    public init(kind: AgentKind, resumed: Bool, alreadyRetried: Bool, elapsed: Duration, code: Int32) {
        self.kind = kind
        self.resumed = resumed
        self.alreadyRetried = alreadyRetried
        self.elapsed = elapsed
        self.code = code
    }

    public var action: AgentExitAction {
        guard kind != .shell, elapsed < SessionResume.earlyExitWindow else { return .exited }
        if code == Self.commandNotFoundCode { return .cliMissing }
        guard Self.resumableKinds.contains(kind) else { return .exited }
        let retry = SessionResume.shouldRetryFresh(resumed: resumed, elapsed: elapsed, alreadyRetried: alreadyRetried)
        return retry ? .retryFresh : .exitedImmediately
    }
}
