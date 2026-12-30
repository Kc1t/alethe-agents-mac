import Foundation

extension WorkspaceDocument {
    public var quickShellProject: ProjectID? {
        let focused = workspace.focusedPaneID.flatMap { pane($0)?.project.id }
        return [workspace.selectedProjectID, focused, workspace.openProjectIDs.first].compactMap(\.self)
            .first { project($0) != nil }
    }

    @discardableResult
    public mutating func openQuickShell(in projectID: ProjectID) -> PaneID? {
        guard let id = addPane(to: projectID, tab: PaneTab(agent: "shell")) else { return nil }
        focusWebPane(id)
        return id
    }

    @discardableResult
    public mutating func duplicatePane(_ id: PaneID) -> PaneID? {
        guard let (project, source) = pane(id), source.content.isTerminal, let tab = source.activeTab else {
            return nil
        }
        var copy = PaneTab(agent: tab.agent, title: tab.title, workingDirectory: tab.workingDirectory,
                           unrestricted: tab.unrestricted, extraArguments: tab.extraArguments)
        copy.useRouter9 = tab.useRouter9
        guard let created = addPane(to: project.id, tab: copy) else { return nil }
        updatePane(created) {
            $0.gridID = source.gridID
            $0.orchestrate = source.orchestrate
        }
        focusWebPane(created)
        return created
    }
}
