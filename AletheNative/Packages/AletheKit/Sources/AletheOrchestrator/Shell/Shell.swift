import AletheIntegrations
import Foundation

public enum ShellStatus: String, Hashable, Sendable {
    case running
    case exited
    case stopped
}

public struct ShellOwner: Hashable, Sendable {
    public static let plannerKind = "planner"
    public static let workerKind = "worker"

    public var kind: String
    public var id: String

    public init(kind: String, id: String) {
        self.kind = kind
        self.id = id
    }

    public static func planner(_ id: String) -> ShellOwner { ShellOwner(kind: plannerKind, id: id) }

    public var json: OrderedJSON { ["kind": .string(kind), "id": .string(id)] }

    public init?(json: OrderedJSON?) {
        guard let object = json?.objectValue, let kind = object["kind"]?.stringValue,
              [Self.plannerKind, Self.workerKind].contains(kind),
              let id = object["id"]?.stringValue, !id.isEmpty else { return nil }
        self.init(kind: kind, id: id)
    }
}

public struct Shell: Hashable, Sendable, Identifiable {
    public static let ptyPrefix = "orchestrator-"

    public var id: String
    public var name: String
    public var command: String
    public var cwd: String
    public var owner: ShellOwner?
    public var status: ShellStatus
    public var exitCode: Int32?
    public var startedAtMs: UInt64
    public var run: UInt64
    public var lastOutput: String

    public init(id: String, name: String, command: String, cwd: String, owner: ShellOwner?,
                status: ShellStatus = .running, exitCode: Int32? = nil, startedAtMs: UInt64 = 0,
                run: UInt64 = 1, lastOutput: String = "") {
        self.id = id
        self.name = name
        self.command = command
        self.cwd = cwd
        self.owner = owner
        self.status = status
        self.exitCode = exitCode
        self.startedAtMs = startedAtMs
        self.run = run
        self.lastOutput = lastOutput
    }

    public var ptyID: String { Self.ptyPrefix + id }

    public var exitCodeJSON: OrderedJSON { exitCode.map { OrderedJSON.integer(Int($0)) } ?? .null }

    public var json: OrderedJSON {
        [
            "id": .string(id),
            "name": .string(name),
            "command": .string(command),
            "cwd": .string(cwd),
            "owner": owner?.json ?? .null,
            "status": .string(status.rawValue),
            "exitCode": exitCodeJSON,
            "startedAtMs": .unsigned(startedAtMs),
            "ptyId": .string(ptyID),
        ]
    }

    public var record: OrderedJSON {
        var object = json.objectValue ?? [:]
        object["lastOutput"] = .string(lastOutput)
        return .object(object)
    }

    public init?(record: OrderedJSON) {
        guard let object = record.objectValue, let id = object["id"]?.stringValue,
              let command = object["command"]?.stringValue else { return nil }
        let owner = ShellOwner(json: object["owner"]) ?? object["plannerId"]?.stringValue.map(ShellOwner.planner)
        let code = object["exitCode"]?.intValue.map { Int32(truncatingIfNeeded: $0) }
        self.init(
            id: id, name: object["name"]?.stringValue ?? "", command: command, cwd: object["cwd"]?.stringValue ?? "",
            owner: owner, status: .stopped, exitCode: code,
            startedAtMs: object["startedAtMs"]?.uint64Value ?? 0, run: 0,
            lastOutput: object["lastOutput"]?.stringValue ?? ""
        )
    }

    public func isRunning(_ command: String, in cwd: String) -> Bool {
        status == .running && self.command == command && self.cwd == cwd
    }

    func isCurrent(_ id: String, run: UInt64) -> Bool {
        self.id == id && self.run == run && status == .running
    }
}
