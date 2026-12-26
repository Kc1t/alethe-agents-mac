import Foundation

public enum WorkerPanes {
    public static let maximum = 8
    public static let closeDelay: Duration = .milliseconds(1_500)
}

extension WorkspaceDocument {
    public func workerPane(for jobId: String) -> Pane? {
        projects.lazy.flatMap(\.panes).first { $0.content.workerJobId == jobId }
    }

    @discardableResult
    public mutating func openWorkerPane(jobId: String, plannerTab: TabID?, fallback: ProjectID?) -> PaneID? {
        let planner = plannerTab.flatMap { paneHolding($0) }
        guard let projectID = planner?.project.id ?? fallback, let project = project(projectID),
              workerPane(for: jobId) == nil,
              project.panes.filter({ $0.content.workerJobId != nil }).count < WorkerPanes.maximum else { return nil }
        if let planner { showPlanner(planner.pane.id) }
        var pane = Pane(content: .worker(jobId: jobId, plannerId: planner?.pane.id.rawValue))
        pane.gridID = planner?.pane.gridID ?? self.project(projectID)?.shownGridID
        updateProject(projectID) { $0.panes.append(pane) }
        let weightsKey = self.project(projectID)?.weightsKey(of: pane.id) ?? projectID.rawValue
        workspace.gridWeights.removeValue(forKey: weightsKey)
        open(projectID)
        return pane.id
    }

    public mutating func closeWorkerPanes(for jobIds: Set<String>) {
        let panes = projects.flatMap(\.panes).filter { $0.content.workerJobId.map { jobIds.contains($0) } ?? false }
        for pane in panes { closePane(pane.id) }
    }

    public mutating func repairForLaunch() {
        dropWorkerPanes()
        repair()
    }

    public mutating func dropWorkerPanes() {
        let isWorker: (Pane) -> Bool = { $0.content.workerJobId != nil }
        for index in projects.indices where projects[index].panes.contains(where: isWorker) {
            projects[index].panes.removeAll(where: isWorker)
            projects[index].reconcilePaneGroups()
        }
    }

    private mutating func showPlanner(_ paneID: PaneID) {
        guard let (project, pane) = pane(paneID) else { return }
        let grid = pane.gridID.flatMap { id in project.namedGrids.contains { $0.id == id } ? id : nil }
        guard project.shownGridID != grid else { return }
        restoreGrid(holding: paneID)
        activateGrid(grid, in: project.id)
    }
}
