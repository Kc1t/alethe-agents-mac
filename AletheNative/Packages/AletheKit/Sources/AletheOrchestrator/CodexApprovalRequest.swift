import AletheIntegrations
import Foundation

public struct CodexApprovalRequest: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case command
        case fileChange
        case permissions
    }

    public var rpcID: OrderedJSON
    public var kind: Kind
    public var command: String?
    public var cwd: String?
    public var reason: String?
    public var permissions: OrderedJSON?
    public var askedAtMs: UInt64

    public init(rpcID: OrderedJSON, kind: Kind, command: String?, cwd: String?, reason: String?,
                permissions: OrderedJSON? = nil, askedAtMs: UInt64) {
        self.rpcID = rpcID
        self.kind = kind
        self.command = command
        self.cwd = cwd
        self.reason = reason
        self.permissions = permissions
        self.askedAtMs = askedAtMs
    }

    static let methods: [String: Kind] = [
        "item/commandExecution/requestApproval": .command,
        "item/fileChange/requestApproval": .fileChange,
        "item/permissions/requestApproval": .permissions,
    ]

    public var json: OrderedJSON {
        var object: OrderedJSONObject = [
            "rpcId": rpcID,
            "kind": .string(kind.rawValue),
            "command": .optional(command),
            "cwd": .optional(cwd),
            "reason": .optional(reason),
        ]
        object["permissions"] = permissions
        object["askedAtMs"] = .unsigned(askedAtMs)
        return .object(object)
    }

    public func answer(_ decision: CodexApprovalDecision) -> OrderedJSON {
        ["id": rpcID, "result": result(decision)]
    }

    private func result(_ decision: CodexApprovalDecision) -> OrderedJSON {
        guard kind == .permissions else { return ["decision": .string(decision.wireValue)] }
        let scopes: [CodexApprovalDecision: String] = [.accept: "turn", .acceptForSession: "session"]
        guard let scope = scopes[decision] else { return ["permissions": .object([:])] }
        let asked = permissions?.objectValue.map(OrderedJSON.object) ?? .object([:])
        return ["permissions": asked, "scope": .string(scope)]
    }
}

public enum CodexApprovalDecision: String, Hashable, Sendable, CaseIterable {
    case accept
    case acceptForSession
    case decline
    case abort

    public init?(named name: String) {
        self.init(rawValue: name == "cancel" ? Self.abort.rawValue : name)
    }

    public static let advertised = "accept, acceptForSession, decline, cancel"

    public var wireValue: String {
        self == .abort ? "cancel" : rawValue
    }
}
