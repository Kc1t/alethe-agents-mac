import AletheDesign
import AletheModel
import SwiftUI

@MainActor
enum ProjectGridManager {
    enum Action: String {
        case archive, rename, delete

        func encoded(_ grid: ProjectGridID) -> String { "\(rawValue):\(grid.rawValue)" }

        static func decode(_ value: String) -> (Action, ProjectGridID)? {
            let parts = value.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, let action = Action(rawValue: parts[0]) else { return nil }
            return (action, ProjectGridID(rawValue: parts[1]))
        }
    }

    static func show(for project: ProjectID, environment: AppEnvironment, workspace: WorkspaceModel,
                     undoManager: UndoManager?) {
        Task {
            while true {
                let outcome = await WebDialogCenter.shared.present(width: 520) { finish in
                    ProjectGridManagerModal(projectID: project, workspace: workspace, environment: environment,
                                            undoManager: undoManager, finish: finish)
                }
                guard case .confirmed(let value) = outcome, let (action, grid) = Action.decode(value) else { return }
                await perform(action, on: grid, in: Context(project: project, environment: environment,
                                                            workspace: workspace, undoManager: undoManager))
            }
        }
    }

    private struct Context {
        let project: ProjectID
        let environment: AppEnvironment
        let workspace: WorkspaceModel
        let undoManager: UndoManager?
    }

    private static func perform(_ action: Action, on grid: ProjectGridID, in context: Context) async {
        let handlers: [Action: () async -> Void] = [
            .archive: {
                await ProjectGridArchive.confirmAndArchive(grid, in: context.project, environment: context.environment,
                                                           workspace: context.workspace,
                                                           undoManager: context.undoManager)
            },
            .rename: {
                await ProjectGridPrompts.renameGridInWeb(grid, in: context.project, workspace: context.workspace,
                                                         undoManager: context.undoManager)
            },
            .delete: {
                await ProjectGridPrompts.deleteGridInWeb(grid, in: context.project, workspace: context.workspace,
                                                         undoManager: context.undoManager)
            },
        ]
        await handlers[action]?()
    }
}

private struct ProjectGridManagerModal: View {
    let projectID: ProjectID
    let workspace: WorkspaceModel
    let environment: AppEnvironment
    let undoManager: UndoManager?
    let finish: (WebDialogCenter.Outcome) -> Void
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        let project = workspace.document.project(projectID)
        GitWebModal(close: cancel, closeIdentifier: "projectGrid.manage.close") {
            Text("projectGrid.web.manage")
        } content: {
            VStack(alignment: .leading, spacing: metrics.size(14)) {
                if let project {
                    section("projectGrid.web.open", grids: project.openGrids, empty: "projectGrid.web.openEmpty",
                            in: project)
                    section("projectGrid.web.archivedTitle", grids: project.archivedGrids,
                            empty: "projectGrid.web.archivedEmpty", in: project)
                    Text("projectGrid.manage.hint").font(metrics.font(size: 11)).foregroundStyle(theme[.fgFaint])
                }
            }
        } footer: {
            Spacer(minLength: 0)
            Button("projectGrid.web.done", action: cancel)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("projectGrid.manage.done")
        }
    }

    private func section(_ title: LocalizedStringKey, grids: [ProjectGrid], empty: LocalizedStringKey,
                         in project: Project) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(2)) {
            HStack(spacing: metrics.size(6)) {
                Text(title)
                Text(verbatim: String(grids.count)).foregroundStyle(theme[.fgFaint].opacity(0.8))
            }
            .font(metrics.font(size: 11, weight: .semibold)).foregroundStyle(theme[.fgFaint])
            .padding(.bottom, metrics.size(2))
            if grids.isEmpty {
                Text(empty).font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
                    .padding(.vertical, metrics.size(4))
            }
            ForEach(grids) { grid in
                ProjectGridManagerRow(grid: grid, project: project, workspace: workspace, environment: environment,
                                      undoManager: undoManager, finish: finish)
            }
        }
    }

    private func cancel() { finish(.cancelled) }
}
