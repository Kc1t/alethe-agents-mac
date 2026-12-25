import AletheIntegrations

extension WorkspaceControl {
    private struct Choice {
        var picked: [ControlledTerminal] = []
        var skipped: [(terminal: ControlledTerminal, refusal: SuspensionPlan.Refusal)] = []
    }

    func suspend(_ arguments: OrderedJSONObject, caller: String) async throws -> OrderedJSON {
        let ids = arguments["terminalIds"]?.arrayValue?.compactMap(\.stringValue)
        let oldest = arguments["oldest"]?.intValue
        guard (ids == nil) != (oldest == nil) else {
            throw OrchestratorToolError("pass either oldest or terminalIds")
        }
        let candidates = try ids.map { try $0.map(terminal) }
            ?? SuspensionPlan.oldestFirst(terminals.filter(\.isRunning))
        let count = ids?.count ?? oldest ?? 0
        guard count > 0 else { throw OrchestratorToolError("ask for at least one terminal") }
        let minutes = max(0, arguments["idleMinutes"]?.intValue ?? SuspensionPlan.defaultIdleMinutes)
        let choice = await choose(count, from: candidates, caller: caller, idleSeconds: ids == nil ? minutes * 60 : 0)
        host.suspend(choice.picked.map(\.id))
        followed.unlink(followed.links.filter { link in choice.picked.contains { $0.id == link.agent } })
        return [
            "suspended": .array(choice.picked.map { picked in
                [
                    "terminalId": .string(picked.id),
                    "title": .string(picked.title),
                    "quietSeconds": .integer(picked.quietSeconds ?? 0),
                    "memoryMB": .integer(picked.memoryMB ?? 0),
                ]
            }),
            "freedMB": .integer(choice.picked.reduce(0) { $0 + ($1.memoryMB ?? 0) }),
            "skipped": .array(choice.skipped.map { skipped in
                [
                    "terminalId": .string(skipped.terminal.id),
                    "title": .string(skipped.terminal.title),
                    "reason": .string(skipped.refusal.rawValue),
                ]
            }),
        ]
    }

    private func choose(
        _ count: Int,
        from candidates: [ControlledTerminal],
        caller: String,
        idleSeconds: Int
    ) async -> Choice {
        var choice = Choice()
        for candidate in candidates where choice.picked.count < count {
            if let refusal = SuspensionPlan.refusal(for: candidate, caller: caller, idleSeconds: idleSeconds) {
                choice.skipped.append((candidate, refusal))
            } else if await host.canResume(candidate.id) {
                choice.picked.append(candidate)
            } else {
                choice.skipped.append((candidate, .notResumable))
            }
        }
        return recheck(choice, caller: caller, idleSeconds: idleSeconds)
    }

    private func recheck(_ choice: Choice, caller: String, idleSeconds: Int) -> Choice {
        var result = Choice(skipped: choice.skipped)
        for picked in choice.picked {
            guard let current = try? terminal(picked.id) else { continue }
            if let refusal = SuspensionPlan.refusal(for: current, caller: caller, idleSeconds: idleSeconds) {
                result.skipped.append((current, refusal))
            } else {
                result.picked.append(current)
            }
        }
        return result
    }
}
