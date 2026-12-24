import AletheDesign
import AletheGitControl
import AletheModel
import AlethePluginKit
import AletheRemote
import AletheTodos
import SwiftUI

enum PluginViewRegistry {
    static func title(for tab: SidebarTabContribution) -> LocalizedStringKey {
        if case ComputersPlugin.viewID = tab.viewID {
            "computers.title"
        } else if case TodosPlugin.viewID = tab.viewID {
            "rightSidebar.todos"
        } else if case DocsView.tabID = tab.viewID {
            "rightSidebar.docs"
        } else if case PullRequestsView.tabID = tab.viewID {
            "rightSidebar.pullRequests"
        } else if case AgentsView.tabID = tab.viewID {
            "rightSidebar.agents"
        } else if case QueueView.tabID = tab.viewID {
            "queue.title"
        } else if case GSDSyncView.tabID = tab.viewID {
            "rightSidebar.gsdSync"
        } else if case McpPanel.tabID = tab.viewID {
            "rightSidebar.mcp"
        } else if case "jev" = tab.viewID {
            "rightSidebar.jev"
        } else if case "plugins" = tab.viewID {
            "rightSidebar.plugins"
        } else {
            LocalizedStringKey(tab.title)
        }
    }

    @MainActor @ViewBuilder
    static func view(for viewID: String) -> some View {
        if case ComputersPlugin.viewID = viewID {
            ComputersSidebar()
        } else if case TodosPlugin.viewID = viewID {
            TodosView()
        } else if case DocsView.tabID = viewID {
            DocsView()
        } else if case PullRequestsView.tabID = viewID {
            PullRequestsView()
        } else if case AgentsView.tabID = viewID {
            AgentsView()
        } else if case QueueView.tabID = viewID {
            QueueView()
        } else if case GSDSyncView.tabID = viewID {
            GSDSyncView()
        } else if case McpPanel.tabID = viewID {
            McpPanel()
        } else if case "jev" = viewID {
            WebVoiceHistoryPanel()
        } else if case "plugins" = viewID {
            PluginsWebPanel()
        } else {
            ExtensionOrUnavailable(viewID: viewID)
        }
    }

    @MainActor @ViewBuilder
    static func sheet(for viewID: String, workspace: WorkspaceModel, undoManager: UndoManager?,
                      projectID: ProjectID?) -> some View {
        if case GitControlPlugin.viewID = viewID {
            GitControlSheet(workspace: workspace, undoManager: undoManager, projectID: projectID)
        } else {
            ContentUnavailableView("rightSidebar.unavailable", systemImage: "puzzlepiece.extension")
        }
    }
}

private struct ExtensionOrUnavailable: View {
    let viewID: String
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        if let identity = environment.extensions?.identity(forViewID: viewID) {
            ExtensionTabView(identity: identity)
        } else {
            ContentUnavailableView("rightSidebar.unavailable", systemImage: "puzzlepiece.extension")
        }
    }

    @MainActor @ViewBuilder
    static func sheet(for viewID: String, workspace: WorkspaceModel, undoManager: UndoManager?,
                      projectID: ProjectID?) -> some View {
        if case GitControlPlugin.viewID = viewID {
            GitControlSheet(workspace: workspace, undoManager: undoManager, projectID: projectID)
        } else {
            ContentUnavailableView("rightSidebar.unavailable", systemImage: "puzzlepiece.extension")
        }
    }
}
