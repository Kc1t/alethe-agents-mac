extension WorkspaceDocument {
    public mutating func isolate(_ paneID: PaneID?) {
        guard let paneID, let (project, _) = pane(paneID) else {
            workspace.isolatedPaneID = nil
            workspace.fullscreenProjectID = nil
            return
        }
        if activeWorkspaceTab?.shownIDs?.contains(paneID) != true {
            reveal(paneID)
            open(project.id)
        }
        setFullscreen(project.id)
        workspace.isolatedPaneID = paneID
        workspace.focusedPaneID = paneID
    }
}
