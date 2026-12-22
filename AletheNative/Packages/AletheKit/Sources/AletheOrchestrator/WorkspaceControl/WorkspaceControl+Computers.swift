import AletheIntegrations
import Foundation

extension WorkspaceControl {
    static let computersTool = "alethe_computers"
    static let readTool = "alethe_read_terminal"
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
        let reply = try await relay(tool, arguments, to: computer)
        track(tool, arguments, reply: reply, on: computer, caller: caller)
        return reply
    }

    private func track(
        _ tool: String, _ arguments: OrderedJSONObject, reply: OrderedJSON, on computer: String, caller: String
    ) {
        let isSending = Self.sendingTools.contains(tool) && arguments.text("message") != nil
        if isSending, let id = reply.objectValue?["terminalId"]?.stringValue {
            follow(id, on: computer, for: caller, hasWorked: true)
        } else if tool == Self.readTool, let id = arguments.text("terminalId"), !Self.isStillWorking(reply) {
            let isAsking = reply.objectValue?["terminal"]?.objectValue?["activity"]?.stringValue == "needs_input"
            let hasWaited = arguments["wait"]?.boolValue == true && !isAsking
            let known = followed.follows(of: caller, among: [id])
            followed.take(known.filter { $0.news != nil })
            if hasWaited { followed.remove(planner: caller, terminal: id) }
        }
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
