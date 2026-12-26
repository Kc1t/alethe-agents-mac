import AletheIntegrations
import AletheOrchestrator
import Foundation

struct OrchestratorShellSetup: Sendable {
    var shell: String
    var environment: [String: String]
    var registry: WorkerRegistry

    func host() -> ProcessShellHost {
        ProcessShellHost(shell: shell, environment: environment, registry: registry)
    }
}

extension OrchestratorService {
    func showShells(_ visible: Bool) {
        shellsWanted = visible
        guard let preparing else { return }
        Task {
            guard let core = await preparing.value else { return }
            await syncShells(core)
        }
    }

    func syncShells(_ core: OrchestratorCore) async {
        await core.useShellHost(shellsWanted ? shellSetup?.host() : nil)
    }

    func shellOutput(_ id: String, lines: Int) async -> String? {
        guard let core = await prepared() else { return nil }
        return try? await core.shellOutput(id, lines: lines).objectValue?["output"]?.stringValue
    }

    func control(shell id: String, _ control: ShellControl) async throws {
        guard let core = await prepared() else { throw OrchestratorToolError("the orchestrator is not running") }
        if control == .stop {
            _ = try await core.stopShell(id)
        } else if control == .remove {
            _ = try await core.removeShell(id)
        } else {
            _ = try await core.restartShell(id)
        }
    }
}
