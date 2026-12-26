import AletheIntegrations
import Foundation

extension OrchestratorCore {
    public var hasShellHost: Bool { configuration.shellHost != nil }

    public func useShellHost(_ host: (any ShellHost)?) async {
        guard !isShutDown else { return }
        guard let previous = configuration.shellHost else {
            configuration.shellHost = host
            notify()
            return
        }
        guard host == nil else { return }
        configuration.shellHost = nil
        notify()
        let earlier = retiringShells
        let ending = Task {
            await earlier?.value
            await self.endShells(on: previous)
            self.notify()
            self.persist()
        }
        retiringShells = ending
        await ending.value
    }

    func shellTool(name: String, arguments: OrderedJSONObject, planner: String?)
        async throws(OrchestratorToolError) -> OrderedJSON {
        if case "alethe_shell_output" = name {
            let shellID = try Self.requiredArgument(arguments, "shellId")
            let asked = arguments["lines"]?.uint64Value.map { Int(clamping: $0) }
            let lines = asked ?? OrchestratorShells.defaultOutputLines
            return try await shellOutput(shellID, lines: lines)
        }
        let command = try Self.requiredArgument(arguments, "command")
        let folder = planner.flatMap { id in planners.first { $0.id == id }?.cwd }
        let cwd = arguments["cwd"]?.stringValue ?? folder ?? FileManager.default.currentDirectoryPath
        return try await openShell(command: command, name: arguments["name"]?.stringValue, cwd: cwd, planner: planner)
    }

    public func openShell(command: String, name: String?, cwd: String, planner: String?)
        async throws(OrchestratorToolError) -> OrderedJSON {
        guard !isShutDown else { throw Self.shuttingDown }
        let host = try requireShellHost()
        let command = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty else { throw OrchestratorToolError("command is empty") }
        if let index = shells.firstIndex(where: { $0.isRunning(command, in: cwd) }) {
            shells[index].owner = planner.map(ShellOwner.planner)
            notify()
            persist()
            var reply = Self.opened(shells[index])
            reply["reused"] = .bool(true)
            return .object(reply)
        }
        shellCounter += 1
        let label = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let shell = Shell(id: OrchestratorID.shell(shellCounter),
                          name: label.isEmpty ? ShellText.defaultName(command) : label, command: command, cwd: cwd,
                          owner: planner.map(ShellOwner.planner), startedAtMs: Self.nowMs())
        shells.append(shell)
        notify()
        do {
            try await host.open(shell.id, run: shell.run, command: command, cwd: cwd,
                                onExit: exitReporter(shell.id, run: shell.run))
            try await confirmOpened(shell.id, run: shell.run, on: host)
        } catch {
            shells.removeAll { $0.id == shell.id }
            notify()
            throw error
        }
        persist()
        return .object(Self.opened(shell))
    }

    public func shellOutput(_ id: String, lines: Int) async throws(OrchestratorToolError) -> OrderedJSON {
        let host = try requireShellHost()
        let shell = try knownShell(id)
        let count = min(max(lines, 1), OrchestratorShells.maxOutputLines)
        var printed = shell.lastOutput
        if shell.status == .running { printed = await host.output(id, maxBytes: OrchestratorShells.outputBytes) }
        return [
            "shellId": .string(shell.id),
            "status": .string(shell.status.rawValue),
            "exitCode": shell.exitCodeJSON,
            "output": .string(ShellText.tail(printed, lines: count)),
        ]
    }

    func shellExited(_ id: String, run: UInt64, code: Int32?) async {
        guard let host = configuration.shellHost, shells.contains(where: { $0.isCurrent(id, run: run) }) else { return }
        let printed = await host.output(id, maxBytes: OrchestratorShells.outputBytes)
        guard let index = shells.firstIndex(where: { $0.isCurrent(id, run: run) }) else { return }
        shells[index].status = .exited
        shells[index].exitCode = code
        shells[index].lastOutput = ShellText.tail(printed, lines: OrchestratorShells.maxOutputLines)
        notify()
        persist()
    }

    public func stopShell(_ id: String) async throws(OrchestratorToolError) -> OrderedJSON {
        let host = try requireShellHost()
        guard try knownShell(id).status == .running else { throw OrchestratorToolError("\(id) is not running") }
        let printed = await host.output(id, maxBytes: OrchestratorShells.outputBytes)
        if let index = shellIndex(id) {
            shells[index].status = .stopped
            shells[index].lastOutput = ShellText.tail(printed, lines: OrchestratorShells.maxOutputLines)
        }
        notify()
        persist()
        try await host.stop(id)
        return try knownShell(id).json
    }

    public func restartShell(_ id: String) async throws(OrchestratorToolError) -> OrderedJSON {
        guard !isShutDown else { throw Self.shuttingDown }
        let host = try requireShellHost()
        guard let index = shellIndex(id) else { throw OrchestratorToolError("unknown shell \(id)") }
        shells[index].status = .stopped
        let shell = shells[index]
        try await host.stop(id)
        guard !isShutDown, configuration.shellHost === host else { throw Self.shuttingDown }
        guard let current = shellIndex(id) else { throw OrchestratorToolError("unknown shell \(id)") }
        shells[current].run += 1
        shells[current].status = .running
        shells[current].exitCode = nil
        shells[current].startedAtMs = Self.nowMs()
        shells[current].lastOutput = ""
        let run = shells[current].run
        notify()
        do {
            try await host.open(id, run: run, command: shell.command, cwd: shell.cwd,
                                onExit: exitReporter(id, run: run))
            try await confirmOpened(id, run: run, on: host)
        } catch {
            if let failed = shellIndex(id), shells[failed].run == run { shells[failed].status = .stopped }
            notify()
            throw error
        }
        persist()
        return try knownShell(id).json
    }

    public func removeShell(_ id: String) async throws(OrchestratorToolError) -> OrderedJSON {
        let host = try requireShellHost()
        guard try knownShell(id).status != .running else {
            throw OrchestratorToolError("stop \(id) before removing it")
        }
        try? await host.stop(id)
        shells.removeAll { $0.id == id }
        notify()
        persist()
        return ["removed": .string(id)]
    }

    func endShells() async {
        await retiringShells?.value
        guard let host = configuration.shellHost else { return }
        await endShells(on: host)
    }

    private func endShells(on host: any ShellHost) async {
        let running = shells.filter { $0.status == .running }.map(\.id)
        for id in running {
            if let index = shellIndex(id) { shells[index].status = .stopped }
        }
        for id in running {
            let printed = await host.output(id, maxBytes: OrchestratorShells.outputBytes)
            guard let index = shellIndex(id), shells[index].status == .stopped else { continue }
            shells[index].lastOutput = ShellText.tail(printed, lines: OrchestratorShells.maxOutputLines)
        }
        await host.close()
    }

    private func confirmOpened(_ id: String, run: UInt64, on host: any ShellHost) async throws(OrchestratorToolError) {
        let wanted = !isShutDown && configuration.shellHost === host
        let started = shells.contains { $0.id == id && $0.run == run && $0.status != .stopped }
        guard !wanted || !started else { return }
        try? await host.stop(id)
        if let index = shellIndex(id), shells[index].run == run { shells[index].status = .stopped }
        throw wanted ? OrchestratorToolError("\(id) was stopped while it started") : Self.shuttingDown
    }

    func adoptShells(_ restored: OrchestratorRestore) {
        for shell in restored.shells where !shells.contains(where: { $0.id == shell.id }) { shells.append(shell) }
        shellCounter = max(shellCounter, restored.shellCounter)
    }

    private static let shuttingDown = OrchestratorToolError("the orchestrator is shutting down")

    private func requireShellHost() throws(OrchestratorToolError) -> any ShellHost {
        guard let host = configuration.shellHost else {
            throw OrchestratorToolError("shells are not available in this build")
        }
        return host
    }

    private func shellIndex(_ id: String) -> Int? { shells.firstIndex { $0.id == id } }

    private func knownShell(_ id: String) throws(OrchestratorToolError) -> Shell {
        guard let index = shellIndex(id) else { throw OrchestratorToolError("unknown shell \(id)") }
        return shells[index]
    }

    private func exitReporter(_ id: String, run: UInt64) -> @Sendable (Int32?) -> Void {
        { [weak self] code in
            Task { await self?.shellExited(id, run: run, code: code) }
        }
    }

    private static func opened(_ shell: Shell) -> OrderedJSONObject {
        ["shellId": .string(shell.id), "name": .string(shell.name), "cwd": .string(shell.cwd),
         "status": .string(shell.status.rawValue)]
    }
}
