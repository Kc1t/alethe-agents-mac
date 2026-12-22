import AletheIntegrations
import Foundation

extension WorkspaceControl {
    static let computersTool = "alethe_computers"
    nonisolated static let readTool = "alethe_read_terminal"
    private static let thisComputer = "this"
    private static let remoteWaitMs = 15_000

    static let toolsForLinkedComputers: Set<String> = Set(calls.keys)
        .subtracting([computersTool, reportTool])
    private static let sendingTools: Set<String> = ["alethe_open_terminal", "alethe_prompt_terminal"]
    nonisolated private static let linkedPrefix = "computer:"

    public static func linkedCaller(_ link: String) -> String { linkedPrefix + link }

    static func isLinked(_ caller: String) -> Bool { linkedComputer(of: caller) != nil }

    nonisolated static func linkedComputer(of caller: String) -> String? {
        caller.hasPrefix(linkedPrefix) ? String(caller.dropFirst(linkedPrefix.count)) : nil
    }

    public func callFromLinkedComputer(
        _ link: String, tool: String, arguments: OrderedJSONObject
    ) async throws -> OrderedJSON {
        guard Self.toolsForLinkedComputers.contains(tool) else { throw OrchestratorToolError("unknown tool \(tool)") }
        guard arguments["computer"] == nil else {
            throw OrchestratorToolError("a linked computer cannot pass a call on to another one")
        }
        return try await callTool(name: tool, arguments: arguments, planner: Self.linkedCaller(link))
    }

    func isThisComputer(_ reference: String) -> Bool {
        [Self.thisComputer, computers?.thisComputer.name]
            .contains { $0?.caseInsensitiveCompare(reference) == .orderedSame }
    }

    func listComputers() async -> OrderedJSON {
        var here: OrderedJSONObject = ["computer": .string(Self.thisComputer)]
        here["name"] = computers.map { .string($0.thisComputer.name) }
        here["platform"] = computers.map { .string($0.thisComputer.platform) }
        let linked = await computers?.statuses() ?? []
        return ["computers": .array([.object(here)] + linked.map(\.json))]
    }

    func forward(
        _ tool: String, _ arguments: OrderedJSONObject, to computer: String, caller: String
    ) async throws -> OrderedJSON {
        guard ![Self.waitTool, Self.reportTool].contains(tool) else {
            throw OrchestratorToolError("\(tool) takes no computer: it already covers the linked ones")
        }
        let known = followed.follows(of: caller, among: arguments.text("terminalId").map { [$0] } ?? []).map(\.number)
        let reply = try await relay(tool, arguments, to: computer)
        if tool == Self.readTool {
            try settle(followed.follows(numbered: known), with: reply, waited: arguments["wait"]?.boolValue == true)
        } else if Self.sendingTools.contains(tool), arguments.text("message") != nil,
                  let id = reply.objectValue?["terminalId"]?.stringValue {
            follow(id, on: computer, for: caller, hasWorked: true)
        }
        return reply
    }

    private func settle(_ read: [FollowedAgents.Follow], with reply: OrderedJSON, waited: Bool) throws {
        if waited { try Self.checkCancellation() }
        guard !Self.isStillWorking(reply) else { return }
        followed.take(read.filter { $0.news != nil })
        if waited, Self.isOver(reply) { followed.remove(read) }
    }

    private static func isOver(_ reply: OrderedJSON) -> Bool {
        let terminal = reply.objectValue?["terminal"]?.objectValue ?? [:]
        return terminal["activity"]?.stringValue != ControlledTerminal.Activity.needsInput.rawValue
            && terminal["firstMessagePending"]?.boolValue != true && terminal["backgroundCommand"]?.boolValue != true
            && (terminal["liveWorkers"]?.intValue ?? 0) == 0
            && terminal["quietSeconds"]?.intValue.map { $0 < ControlledTerminal.quietAfterTurnSeconds } != true
    }

    private func relay(
        _ tool: String, _ arguments: OrderedJSONObject, to computer: String
    ) async throws -> OrderedJSON {
        guard let computers else { throw OrchestratorToolError("no computer is linked to this one") }
        var arguments = arguments
        arguments["computer"] = nil
        guard tool == Self.readTool, arguments["wait"]?.boolValue == true else {
            return Self.labelled(try await computers.call(computer, tool: tool, arguments: arguments))
        }
        let asked = arguments["timeoutMs"]?.uint64Value ?? OrchestratorLimits.defaultCheckWaitMs
        let limit = min(asked, OrchestratorLimits.maxWaitMs)
        let deadline = clock.now.advanced(by: .milliseconds(limit))
        while true {
            let left = max(0, Int((deadline - clock.now) / .milliseconds(1)))
            arguments["timeoutMs"] = .integer(min(left, Self.remoteWaitMs))
            let answer = try await computers.call(computer, tool: tool, arguments: arguments)
            guard Self.isStillWorking(answer.reply), clock.now < deadline, !Task.isCancelled else {
                return Self.labelled(answer)
            }
        }
    }

    private static func isStillWorking(_ reply: OrderedJSON) -> Bool {
        let activity = reply.objectValue?["terminal"]?.objectValue?["activity"]?.stringValue
        let busy: Set<ControlledTerminal.Activity> = [.working, .starting]
        return activity.flatMap(ControlledTerminal.Activity.init(rawValue:)).map(busy.contains) ?? false
    }

    private static func labelled(_ answer: LinkedComputerAnswer) -> OrderedJSON {
        guard var object = answer.reply.objectValue else { return answer.reply }
        object["computer"] = .string(answer.name)
        return .object(object)
    }
}
