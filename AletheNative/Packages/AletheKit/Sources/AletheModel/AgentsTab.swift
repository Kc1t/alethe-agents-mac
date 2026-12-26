import Foundation

extension WorkspaceTab {
    public var isAgents: Bool { paneIDs != nil }
}

extension WorkspaceDocument {
    public var agentsTab: WorkspaceTab? { workspace.tabs.first(where: \.isAgents) }
    public var isShowingAgents: Bool { activeWorkspaceTab?.isAgents == true }
    public var isShowingPaneScope: Bool { activeWorkspaceTab?.shownIDs != nil }

    public func shownPanes(of project: Project) -> [Pane] {
        guard let shown = activeWorkspaceTab?.shownIDs else { return project.visiblePanes }
        return project.panes.filter { shown.contains($0.id) }
    }

    public mutating func setAgentPanes(_ ids: [PaneID], opening: Bool) {
        let known = ids.filter { pane($0) != nil }
        guard let index = workspace.tabs.firstIndex(where: \.isAgents) else {
            guard opening, !known.isEmpty, workspace.tabs.count < Self.maxWorkspaceTabs else { return }
            workspace.tabs.append(makeAgentsTab(known))
            return
        }
        guard !known.isEmpty else {
            closeWorkspaceTab(workspace.tabs[index].id)
            return
        }
        guard workspace.tabs[index].paneIDs != known else { return }
        let isActive = workspace.tabs[index].id == workspace.activeTabID
        let focused = isActive ? workspace.focusedPaneID : workspace.tabs[index].snapshot.focusedPaneID
        workspace.tabs[index].paneIDs = known
        workspace.tabs[index].snapshot = agentsSnapshot(known, focusing: focused)
        workspace.tabs[index].updatedAt = Date()
        if isActive { apply(workspace.tabs[index].snapshot) }
    }

    public mutating func showAgents(_ ids: [PaneID], focusing focus: PaneID? = nil) {
        let known = ids.filter { pane($0) != nil }
        guard !known.isEmpty else { return }
        if workspace.activeTabID != nil { syncActiveTab() }
        var tab = agentsTab ?? makeAgentsTab(known)
        tab.paneIDs = known
        tab.snapshot = agentsSnapshot(known, focusing: focus ?? tab.snapshot.focusedPaneID)
        guard tab.id == workspace.activeTabID else {
            navigate(to: tab, adding: true)
            return
        }
        setAgentPanes(known, opening: false)
        apply(tab.snapshot)
        syncActiveTab()
    }

    mutating func dropAgentsTab() {
        workspace.closedTabs.removeAll(where: \.isAgents)
        if let tab = agentsTab { closeWorkspaceTab(tab.id) }
    }

    private func makeAgentsTab(_ panes: [PaneID]) -> WorkspaceTab {
        var tab = WorkspaceTab(kind: .composition, snapshot: agentsSnapshot(panes, focusing: nil))
        tab.paneIDs = panes
        return tab
    }

    private func agentsSnapshot(_ panes: [PaneID], focusing focus: PaneID?) -> WorkspaceSnapshot {
        let focused = focus.flatMap { panes.contains($0) ? $0 : nil } ?? panes.first
        let owners = panes.compactMap { pane($0)?.project.id }
        let open = owners.enumerated().filter { owners.firstIndex(of: $0.element) == $0.offset }.map(\.element)
        return WorkspaceSnapshot(openProjectIDs: open, focusedPaneID: focused,
                                 selectedProjectID: focused.flatMap(pane)?.project.id, flat: true)
    }
}
