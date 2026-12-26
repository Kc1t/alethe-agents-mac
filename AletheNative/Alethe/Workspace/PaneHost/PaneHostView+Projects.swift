import AletheModel

extension PaneHostView {
    private static func withoutGrid(_ pane: Pane) -> Pane {
        var pane = pane
        pane.gridID = nil
        return pane
    }

    func visibleProjects(document: WorkspaceDocument, flat: Bool,
                                 context: PaneHostContext) -> [ProjectID: Project] {
        var projects: [ProjectID: Project] = [:]
        flatOwners = [:]
        let agents = document.activeWorkspaceTab?.shownIDs
        if flat {
            let open = openIDs.compactMap(document.project)
            for project in open { for pane in document.shownPanes(of: project) { flatOwners[pane.id] = project } }
            let panes = agents?.compactMap { document.pane($0)?.pane } ?? open.flatMap(\.visiblePanes)
            var combined = Project(id: Self.flatID, name: "", folder: "", panes: panes.map(Self.withoutGrid))
            combined.paneGroups = agents == nil ? open.flatMap { $0.paneGroups ?? [] } : nil
            projects[Self.flatID] = combined
        } else {
            for id in openIDs {
                guard var project = document.project(id) else { continue }
                if agents != nil {
                    project.panes = document.shownPanes(of: project).map(Self.withoutGrid)
                    project.activeGridID = nil
                }
                if context.metrics.isWebInterface, let isolated = document.activeWorkspaceTab?.webPaneID {
                    project.panes = project.panes.filter { $0.id == isolated }
                    for index in project.panes.indices { project.panes[index].gridID = nil }
                    project.activeGridID = nil
                }
                projects[id] = project
            }
        }
        return projects
    }
}
