import AletheDesign
import AletheGitControl
import AletheModel
import SwiftUI

struct ProjectToolsMenu: View {
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        SidebarMenuButton("sidebar.revealInFinder", symbol: "folder.fill") { actions.revealInFinder(project) }
        SidebarMenuButton("openIn.vscode", symbol: "chevron.left.forwardslash.chevron.right") {
            OpenInActions.vsCode(project.folder, launchers: environment.launchers)
        }
            .accessibilityIdentifier("openIn.vscode")
        SidebarMenuButton("openIn.browser", symbol: "globe") { OpenInActions.browser(project) }
            .accessibilityIdentifier("openIn.browser")
        if !metrics.isWebInterface {
            SidebarMenuButton("sidebar.designLayout", symbol: "rectangle.split.2x2") {
                environment.editorRequest = .layoutDesigner(.project(project.id))
            }
        }
        WebSubmenu("sidebar.grids", symbol: "square.grid.2x2") {
            ProjectGridsSubmenu(project: project, workspace: actions.workspace, environment: environment,
                                undoManager: actions.undoManager, isWeb: metrics.isWebInterface)
        }
        if metrics.isWebInterface { WebMenuDivider() }
        if environment.hasPluginCommand(GitControlPlugin.openCommandID) {
            SidebarMenuButton("menu.git.control", symbol: "arrow.triangle.branch") {
                environment.openPluginSheet(GitControlPlugin.sheetID, project: project.id)
            }
        }
        SidebarMenuButton("menu.merge.center", symbol: "arrow.triangle.merge") {
            environment.editorRequest = .mergeCenter(project.id)
        }
        SidebarMenuButton("worktrees.manageEllipsis", symbol: "arrow.triangle.branch") {
            environment.editorRequest = .worktrees(project.id)
        }
        SidebarMenuButton("menu.merge.branchTesting", symbol: "testtube.2") {
            environment.editorRequest = .branchTesting(project.id)
        }
        if metrics.isWebInterface { WebMenuDivider() }
        SidebarMenuButton("menu.history.conversations", symbol: "clock") {
            environment.editorRequest = .conversations(project.id)
        }
        SidebarMenuButton("agentLibrary.openEllipsis", symbol: "books.vertical") {
            environment.editorRequest = .agentLibrary(project.id)
        }
        if metrics.isWebInterface {
            SidebarMenuButton("description.menu", symbol: "text.alignleft") {
                DescriptionPrompt.edit(project.id, workspace: actions.workspace, undoManager: actions.undoManager)
            }
        } else {
            ProjectGraphItem(project: project)
            ProjectExtensionItems(project: project, actions: actions)
        }
    }
}

struct ProjectExtensionItems: View {
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        if environment.features.isOn(.orchestrator) {
            SidebarMenuButton("orchestrator.addToProject", symbol: "point.3.connected.trianglepath.dotted") {
                actions.workspace.update(undoManager: actions.undoManager,
                                         actionName: String(localized: "undo.addContent")) {
                    $0.addPane(to: project.id, content: .orchestrator)
                }
            }
            .accessibilityIdentifier("orchestrator.addToProject")
        }
    }
}

struct ProjectGraphItem: View {
    let project: Project
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        if environment.features.isOn(.graphify) {
            Group {
                if metrics.isWebInterface {
                    Button("sidebar.menu.startGraphify", action: open)
                } else {
                    SidebarMenuButton("graphify.openInProject", symbol: "point.3.connected.trianglepath.dotted",
                                      action: open)
                }
            }
            .accessibilityIdentifier("graphify.openInProject")
        }
    }

    private func open() {
        environment.open(.graphify, in: project.id, actionName: String(localized: "undo.addContent"))
    }
}
