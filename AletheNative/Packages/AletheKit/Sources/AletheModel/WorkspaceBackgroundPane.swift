import Foundation

extension WorkspaceDocument {
    public static let descriptionLimit = 2_000

    @discardableResult
    public mutating func addBackgroundPane(
        to projectID: ProjectID, tab: PaneTab, grid: ProjectGridID? = nil
    ) -> PaneID? {
        guard let project = project(projectID) else { return nil }
        var pane = Pane(tabs: [tab])
        let asked = project.openGrids.first { $0.id == grid }?.id
        pane.gridID = asked ?? project.shownGridID
        updateProject(projectID) { $0.panes.append(pane) }
        workspace.gridWeights.removeValue(forKey: weightsKey(of: pane.id, in: projectID))
        return pane.id
    }

    @discardableResult
    public mutating func addBackgroundGrid(named name: String, in projectID: ProjectID) -> ProjectGridID? {
        guard project(projectID) != nil, gridNameProblem(name, in: projectID) == nil else { return nil }
        let grid = ProjectGrid(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        updateProject(projectID) { $0.grids = $0.namedGrids + [grid] }
        return grid.id
    }

    public mutating func describe(
        _ projectID: ProjectID, grid: ProjectGridID? = nil, as text: String, at date: Date = Date()
    ) {
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.descriptionLimit))
        let description = trimmed.isEmpty ? nil : trimmed
        let describedAt = description == nil ? nil : date
        updateProject(projectID) { project in
            guard let grid else {
                project.description = description
                project.describedAt = describedAt
                return
            }
            guard let index = project.grids?.firstIndex(where: { $0.id == grid }) else { return }
            project.grids?[index].description = description
            project.grids?[index].describedAt = describedAt
        }
    }

    private func weightsKey(of pane: PaneID, in projectID: ProjectID) -> String {
        project(projectID)?.weightsKey(of: pane) ?? projectID.rawValue
    }
}
