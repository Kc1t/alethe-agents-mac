import AletheFoundation
import Foundation

extension ChatSession {
    func ensureProcess() async throws {
        let key = ChatProcessKey(state.conversation)
        if process != nil, runningKey == key { return }
        startGeneration += 1
        let generation = startGeneration
        starting = true
        defer { if generation == startGeneration { starting = false } }
        if let old = process {
            detach()
            await old.stop()
        }
        try checkStart(generation)
        let tools = await environment.tools(state.conversation)
        try checkStart(generation)
        let started = try launch(with: tools)
        process = started
        runningKey = key
        listen(to: started)
        do {
            if state.conversation.agent == .codex { try await openCodexThread() }
            try checkStart(generation)
        } catch {
            if process === started { detach() }
            await started.stop()
            throw error
        }
    }

    func cancelStart() {
        cancelledStart = startGeneration
    }

    func write(_ message: JSONObject) throws {
        guard let process else { throw ChatSessionError.notRunning }
        try process.write(message)
    }

    func nextControlId(_ kind: String) -> String {
        controlCount += 1
        return "\(id)-\(kind)-\(controlCount)"
    }

    func detach(_ reason: ChatSessionError = .stopped) {
        process = nil
        runningKey = nil
        steering = [:]
        steerRequests = [:]
        heldForSteering = false
        let link = codex
        codex = ChatCodexLink()
        link.fail(reason)
        settleControls()
    }

    func receive(_ output: ChatProcessOutput, from source: ChatProcess) {
        guard source === process else { return }
        let wasBusy = state.live.busy
        defer { if wasBusy, !state.live.busy { turnEnded() } }
        if case .exit(let code) = output {
            detach()
            settleExit(code: code)
            publish()
            return
        }
        guard case .event(let event) = output else { return }
        if state.conversation.agent == .codex {
            receiveCodex(event)
        } else {
            receiveClaude(event)
        }
    }

    private func checkStart(_ generation: Int) throws {
        guard cancelledStart != generation, generation == startGeneration else { throw ChatSessionError.cancelled }
    }

    private func launch(with tools: ChatToolLaunch) throws -> ChatProcess {
        let agent = state.conversation.agent
        guard let program = environment.program(agent) else { throw ChatSessionError("\(agent.rawValue)_not_found") }
        var options = ChatLaunchOptions(conversation: state.conversation)
        options.browser = environment.browser
        options.mcpConfigs = tools.mcpConfigs
        options.codexConfig = tools.codexConfig
        let arguments = try ChatLaunch.arguments(for: options)
        return try ChatProcess.start(program, arguments: arguments, directory: options.directory)
    }

    private func listen(to started: ChatProcess) {
        Task { [weak self] in
            for await output in started.output {
                await self?.receive(output, from: started)
            }
        }
    }
}
