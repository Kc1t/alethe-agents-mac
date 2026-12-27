import AletheFoundation
@testable import AletheModel
import Foundation
import Testing

@Suite struct WorkerPaneTests {
    private let windowsProject = Data(#"""
    {"id":"web-project","name":"Shop","color":"#ef4444","defaultCwd":"/work/shop","createdAt":10,
     "terminals":[
       {"id":"planner-pane","kind":"terminal","name":"Planner","cwd":"/work/shop","activeTabId":"tab-1",
        "disabled":false,"laneVisible":true,"tabs":[{"id":"tab-1","type":"claude","name":"Claude","cwd":"/work/shop"}]},
       {"id":"worker-abc","kind":"worker","name":"Worker job-01","cwd":"/work/shop","tabs":[],"activeTabId":"",
        "disabled":false,"laneVisible":true,"lastUsedAt":20,"workerJobId":"job-01","workerPlannerId":"planner-pane"}
     ]}
    """#.utf8)

    private func json(_ data: Data) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: data)
    }

    private struct Fixture {
        var document: WorkspaceDocument
        let project: ProjectID
        let planner: PaneTab
        let plannerPane: PaneID

        init() {
            var document = WorkspaceDocument()
            let tab = PaneTab(agent: "claude")
            let project = document.addProject(name: "Shop", folder: "/work/shop")
            plannerPane = document.addPane(to: project, tab: tab) ?? PaneID.make()
            planner = tab
            self.project = project
            self.document = document
        }

        var workers: [String] {
            document.project(project)?.panes.compactMap(\.content.workerJobId) ?? []
        }

        mutating func open(_ job: String) -> PaneID? {
            document.openWorkerPane(jobId: job, plannerTab: planner.id, fallback: nil)
        }
    }

    @Test func aWorkerPaneSavesItsJobAndPlannerUnderTheWindowsNames() throws {
        let content = PaneContent.worker(jobId: "job-01", plannerId: "planner-pane")
        let data = try JSONEncoder().encode(content)
        #expect(try json(data) == .object([
            "kind": .string("worker"), "workerJobId": .string("job-01"), "workerPlannerId": .string("planner-pane"),
        ]))
        #expect(try JSONDecoder().decode(PaneContent.self, from: data) == content)
        #expect(content.kind == .worker && content.kindName == "worker" && !content.isUnknown && !content.isTerminal)
        #expect(content.workerJobId == "job-01")
        #expect(PaneContent.terminal.workerJobId == nil)
    }

    @Test func aWorkerPaneWithoutAPlannerLeavesTheFieldOut() throws {
        let content = PaneContent.worker(jobId: "job-02", plannerId: nil)
        let data = try JSONEncoder().encode(content)
        #expect(try json(data) == .object(["kind": .string("worker"), "workerJobId": .string("job-02")]))
        #expect(try JSONDecoder().decode(PaneContent.self, from: data) == content)
        let bare = try JSONDecoder().decode(PaneContent.self, from: Data(#"{"kind":"worker"}"#.utf8))
        #expect(bare == .worker(jobId: "", plannerId: nil))
    }

    @Test func aWindowsWorkerPaneIsDroppedOnLoadLikeWindowsDoes() throws {
        let project = try WebProjectFile.decode(windowsProject)
        #expect(project.panes.map(\.id.rawValue) == ["planner-pane"])
        let terminals = try json(WebProjectFile.data(project)).objectValue?["terminals"]?.arrayValue ?? []
        #expect(terminals.compactMap { $0.objectValue?["id"]?.stringValue } == ["planner-pane"])
    }

    @Test func aWorkerPaneExportsItsJobToTheWindowsProjectFile() throws {
        let pane = Pane(content: .worker(jobId: "job-07", plannerId: "planner-pane"))
        let project = Project(name: "a", folder: "/a", panes: [pane])
        let terminals = try json(WebProjectFile.data(project)).objectValue?["terminals"]?.arrayValue ?? []
        let terminal = terminals.first?.objectValue
        #expect(terminal?["kind"] == .string("worker"))
        #expect(terminal?["workerJobId"] == .string("job-07"))
        #expect(terminal?["workerPlannerId"] == .string("planner-pane"))
        #expect(terminal?["tabs"] == .array([]))
    }

    @Test func aWorkerOpensBesideItsPlannerOnceAndInThePlannersGrid() {
        var fixture = Fixture()
        let plannerPane = fixture.plannerPane
        fixture.document.updateProject(fixture.project) { project in
            if let index = project.panes.firstIndex(where: { $0.id == plannerPane }) {
                project.panes[index].gridID = ProjectGridID(rawValue: "grid-2")
            }
        }
        let opened = fixture.open("job-01")
        let pane = fixture.document.workerPane(for: "job-01")
        #expect(opened != nil && pane?.id == opened)
        #expect(pane?.content == .worker(jobId: "job-01", plannerId: fixture.plannerPane.rawValue))
        #expect(pane?.gridID == ProjectGridID(rawValue: "grid-2"))
        #expect(fixture.document.project(fixture.project)?.panes.count == 2)
        #expect(fixture.document.workspace.openProjectIDs.contains(fixture.project))
        let again = fixture.open("job-01")
        #expect(again == nil)
        #expect(fixture.document.project(fixture.project)?.panes.count == 2)
    }

    @Test func aWorkerWithoutAKnownPlannerOpensInTheFallbackProject() {
        var fixture = Fixture()
        let unknownPlanner = fixture.document.openWorkerPane(jobId: "job-01", plannerTab: TabID.make(), fallback: nil)
        #expect(unknownPlanner == nil)
        let project = fixture.project
        let fallback = fixture.document.openWorkerPane(jobId: "job-01", plannerTab: nil, fallback: project)
        #expect(fallback != nil)
        #expect(fixture.document.workerPane(for: "job-01")?.content == .worker(jobId: "job-01", plannerId: nil))
    }

    @Test func aProjectHoldsAtMostEightWorkerPanes() {
        var fixture = Fixture()
        for number in 1...10 { _ = fixture.open("job-\(number)") }
        #expect(fixture.workers.count == WorkerPanes.maximum)
        #expect(fixture.workers.first == "job-1" && fixture.workers.last == "job-8")
    }

    @Test func closingAndRestartingTakeWorkerPanesAwayAndKeepThePlanner() {
        var fixture = Fixture()
        for number in 1...3 { _ = fixture.open("job-\(number)") }
        fixture.document.closeWorkerPanes(for: ["job-2"])
        #expect(fixture.workers == ["job-1", "job-3"])
        fixture.document.dropWorkerPanes()
        #expect(fixture.document.project(fixture.project)?.panes.map(\.id) == [fixture.plannerPane])
    }

    @Test func aWorkerBesideAPlannerOnAHiddenGridShowsThatGridAndKeepsTheShownGridsSizes() throws {
        var fixture = Fixture()
        let project = fixture.project
        let newGrid = fixture.document.createGrid(named: "Review", in: project)
        let grid = try #require(newGrid)
        fixture.document.movePane(fixture.plannerPane, toGrid: grid)
        fixture.document.activateGrid(nil, in: project)
        let mainKey = project.rawValue
        let gridKey = "\(project.rawValue):\(grid.rawValue)"
        let sizes = GridWeights(columns: [0.3, 0.7])
        fixture.document.workspace.gridWeights = [mainKey: sizes, gridKey: sizes]
        let newOpened = fixture.open("job-01")
        let opened = try #require(newOpened)
        #expect(fixture.document.pane(opened)?.pane.gridID == grid)
        #expect(fixture.document.project(project)?.shownGridID == grid)
        #expect(fixture.document.workspace.gridWeights[gridKey] == nil)
        #expect(fixture.document.workspace.gridWeights[mainKey] == sizes)
    }

    @Test func launchDropsWorkerPanesBeforeRepairAndKeepsTheUsersSplitSizes() throws {
        var fixture = Fixture()
        let newWorker = fixture.open("job-01")
        let worker = try #require(newWorker)
        let key = try #require(fixture.document.project(fixture.project)?.weightsKey(of: worker))
        let sizes = GridWeights(columns: [0.3, 0.7])
        fixture.document.workspace.gridWeights[key] = sizes
        fixture.document.workspace.focusedPaneID = worker
        fixture.document.workspace.fullscreenProjectID = fixture.project
        fixture.document.workspace.isolatedPaneID = worker
        fixture.document.syncActiveTab()
        #expect(fixture.document.workspace.tabs.contains { $0.snapshot.isolatedPaneID == worker })
        fixture.document.repairForLaunch()
        #expect(fixture.workers.isEmpty)
        #expect(fixture.document.workspace.focusedPaneID != worker && fixture.document.workspace.isolatedPaneID == nil)
        #expect(fixture.document.workspace.tabs.allSatisfy {
            $0.snapshot.focusedPaneID != worker && $0.snapshot.isolatedPaneID != worker
        })
        #expect(fixture.document.workspace.gridWeights[key] == sizes)
    }

    @Test func theWorkersOnScreenPreferenceKeepsItsWindowsNameAndIsOffWhenAbsent() throws {
        var preferences = PreferencesDocument()
        #expect(preferences.workersOnScreen == nil)
        preferences.workersOnScreen = true
        let data = try JSONEncoder().encode(preferences)
        let raw = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(raw["workersOnScreen"] as? Bool == true)
        #expect(try JSONDecoder().decode(PreferencesDocument.self, from: data) == preferences)
        preferences.workersOnScreen = nil
        let absent = try JSONDecoder().decode(PreferencesDocument.self, from: JSONEncoder().encode(preferences))
        #expect(absent.workersOnScreen == nil)
    }
}
