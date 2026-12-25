import AletheIntegrations
import Foundation

extension WorkspaceControl {
    private static let defaultMessages = 4
    private static let maximumMessages = 40
    private static let noConversation = "it has no conversation yet and may be asking the person something"

    static let nextStep = "you get a message when it is done, asks something or stops: end your turn, "
        + "or call alethe_wait if you have nothing else to do"

    func signed(_ message: String, by caller: String) -> String {
        let project = host.projects().first { $0.terminals.contains { $0.id == caller } }
        return AgentNotice.signed(message, project: project?.name)
    }

    func prompt(_ arguments: OrderedJSONObject, caller: String) async throws -> OrderedJSON {
        let message = try arguments.requiredText("message")
        let target = try terminal(arguments.requiredText("terminalId"))
        if let refusal = Self.promptRefusal(for: target, caller: caller) { throw OrchestratorToolError(refusal) }
        if target.isRunning, await host.messages(of: target.id, limit: 1).isEmpty {
            throw OrchestratorToolError(Self.noConversation + ": open a new terminal with your message instead")
        }
        try await host.send(signed(message, by: caller), to: target.id)
        followed.write(nil, for: target.id)
        let started = await hasStarted(target.id)
        follow(target.id, for: caller, hasWorked: started)
        return [
            "terminalId": .string(target.id),
            "resumed": .bool(!target.isRunning),
            "started": .bool(started),
            "next": .string(started
                ? Self.nextStep
                : "the agent has not started on it: read the terminal to see its screen before sending anything again"),
        ]
    }

    func read(_ arguments: OrderedJSONObject, caller: String) async throws -> OrderedJSON {
        let id = try terminal(arguments.requiredText("terminalId")).id
        let waits = arguments["wait"]?.boolValue == true
        let known = followed.follows(of: caller, among: [id]).map(\.number)
        if waits {
            guard id != caller else { throw OrchestratorToolError("you cannot wait for your own terminal") }
            let timeout = arguments["timeoutMs"]?.uint64Value ?? OrchestratorLimits.defaultCheckWaitMs
            await waitUntilSettled(id, for: .milliseconds(min(timeout, OrchestratorLimits.maxWaitMs)))
            try Self.checkCancellation()
        }
        let limit = min(max(arguments["messages"]?.intValue ?? Self.defaultMessages, 1), Self.maximumMessages)
        let messages = await host.messages(of: id, limit: limit)
        let current = try terminal(id)
        if waits { try Self.checkCancellation() }
        settle(followed.follows(numbered: known), as: current, waited: waits)
        var reply: OrderedJSONObject = ["terminal": current.json(caller: caller)]
        reply["messages"] = messages.isEmpty ? nil : .array(messages.map(\.json))
        if messages.isEmpty || current.needsAnswer {
            reply["screen"] = host.screen(of: id).map { .string($0) }
        }
        reply["note"] = .string(Self.note(for: current, hasConversation: !messages.isEmpty))
        return .object(reply)
    }

    static func promptRefusal(for terminal: ControlledTerminal, caller: String) -> String? {
        let rules: [(applies: Bool, refusal: String)] = [
            (terminal.id == caller, "that is your own terminal"),
            (terminal.isShell, "that is a shell, not an agent: run commands in your own terminal"),
            (terminal.needsAnswer, "that agent is waiting for the person's answer: tell them, only they can give it"),
            (terminal.isBusy, "that agent is working: call alethe_read_terminal with wait true, then send it"),
            (terminal.isInUse, "the person is using that terminal right now"),
            (terminal.isBeingTyped, "the person left unsent text in that terminal"),
        ]
        return rules.first(where: \.applies)?.refusal
    }

    private static func note(for terminal: ControlledTerminal, hasConversation: Bool) -> String {
        if terminal.needsAnswer { return "it is waiting for the person's answer: tell them" }
        if terminal.isBusy { return "still working: call alethe_read_terminal with wait true again" }
        if !hasConversation { return noConversation + ": read its screen and tell them" }
        return terminal.isRunning ? "its turn is over" : "it is not running"
    }

    private func hasStarted(_ id: String) async -> Bool {
        let deadline = clock.now.advanced(by: pace.start)
        while clock.now < deadline, !Task.isCancelled {
            guard let current = try? terminal(id) else { return false }
            if current.activity == .working || current.needsAnswer { return true }
            try? await Task.sleep(for: pace.poll)
        }
        return false
    }

    private func waitUntilSettled(_ id: String, for limit: Duration) async {
        let deadline = clock.now.advanced(by: limit)
        var calmSince: ContinuousClock.Instant?
        while clock.now < deadline, !Task.isCancelled {
            guard let current = try? terminal(id), current.isRunning, !current.needsAnswer else { return }
            let calm = current.isBusy ? nil : calmSince ?? clock.now
            if let calm, clock.now - calm >= pace.settle, !current.isPrinting { return }
            calmSince = calm
            try? await Task.sleep(for: pace.poll)
        }
    }
}
