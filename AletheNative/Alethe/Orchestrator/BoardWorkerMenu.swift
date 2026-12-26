import AletheDesign
import AletheIntegrations
import AletheOrchestrator
import SwiftUI

struct BoardWorkerMenu: ViewModifier {
    let job: JobSnapshot
    let board: OrchestratorBoardModel
    @Environment(\.metrics) private var metrics

    func body(content: Content) -> some View {
        if metrics.isWebInterface {
            content.webContextMenu { BoardWorkerMenuItems(job: job, board: board) }
        } else {
            content
        }
    }
}

private struct BoardWorkerMenuItems: View {
    let job: JobSnapshot
    let board: OrchestratorBoardModel
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        ForEach(WorkerMenuItem.items(for: job), id: \.self) { item in
            SidebarMenuButton(item.title, symbol: item.symbol, role: item == .stop ? ButtonRole.destructive : nil) {
                run(item)
            }
            .accessibilityIdentifier("orchestrator.worker.\(job.id).menu.\(item.rawValue)")
        }
    }

    private func run(_ item: WorkerMenuItem) {
        guard item != .open else {
            board.reveal(worker: job.id)
            return
        }
        let (service, notifier, jobID) = (environment.orchestrator, environment.notifier, job.id)
        let key: String.LocalizationValue = item == .stop ? "orchestrator.stopFailed" : "orchestrator.restartFailed"
        let failed = String(localized: key)
        Task {
            do {
                if item == .stop {
                    _ = try await service.cancel(job: jobID)
                } else {
                    _ = try await service.restart(job: jobID)
                }
            } catch {
                let detail = (error as? OrchestratorToolError)?.message ?? error.localizedDescription
                notifier.post(title: failed, body: detail)
            }
        }
    }
}

extension WorkerMenuItem {
    private static let titles: [WorkerMenuItem: String] = [
        .open: "orchestrator.menuOpen", .stop: "orchestrator.menuStop", .restart: "orchestrator.menuRestart",
    ]
    private static let symbols: [WorkerMenuItem: String] = [
        .open: "eye", .stop: "stop", .restart: "arrow.counterclockwise",
    ]

    var title: LocalizedStringKey { LocalizedStringKey(Self.titles[self] ?? "orchestrator.menuOpen") }
    var symbol: String { Self.symbols[self] ?? "eye" }
}

extension OrchestratorService {
    func restart(job: String) async throws -> OrderedJSON {
        guard let core = await prepared() else { throw OrchestratorToolError("the orchestrator is not running") }
        return try await core.restart(job)
    }
}
