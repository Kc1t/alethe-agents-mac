public struct ChatAgent: RawRepresentable, Codable, Hashable, Sendable {
    public static let claude = ChatAgent(rawValue: "claude")
    public static let codex = ChatAgent(rawValue: "codex")

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

public struct ChatPermissionMode: RawRepresentable, Codable, Hashable, Sendable {
    public static let standard = ChatPermissionMode(rawValue: "default")
    public static let acceptEdits = ChatPermissionMode(rawValue: "acceptEdits")
    public static let plan = ChatPermissionMode(rawValue: "plan")
    public static let bypassPermissions = ChatPermissionMode(rawValue: "bypassPermissions")

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

public struct ChatTaskStatus: RawRepresentable, Codable, Hashable, Sendable {
    public static let running = ChatTaskStatus(rawValue: "running")
    public static let completed = ChatTaskStatus(rawValue: "completed")
    public static let failed = ChatTaskStatus(rawValue: "failed")
    public static let stopped = ChatTaskStatus(rawValue: "stopped")

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

public struct ChatPlanStepStatus: RawRepresentable, Codable, Hashable, Sendable {
    public static let pending = ChatPlanStepStatus(rawValue: "pending")
    public static let inProgress = ChatPlanStepStatus(rawValue: "inProgress")
    public static let completed = ChatPlanStepStatus(rawValue: "completed")

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

public struct ChatShellStatus: RawRepresentable, Codable, Hashable, Sendable {
    public static let running = ChatShellStatus(rawValue: "running")
    public static let done = ChatShellStatus(rawValue: "done")
    public static let failed = ChatShellStatus(rawValue: "failed")
    public static let timedOut = ChatShellStatus(rawValue: "timedOut")
    public static let cancelled = ChatShellStatus(rawValue: "cancelled")

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

public enum ChatHandoffScope: String, Codable, Sendable {
    case full
    case userOnly = "user-only"
}
