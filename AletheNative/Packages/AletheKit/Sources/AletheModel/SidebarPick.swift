import Foundation

public struct SidebarPick: Equatable, Sendable {
    public private(set) var panes: [PaneID] = []

    public init() {}

    public func contains(_ id: PaneID) -> Bool { panes.contains(id) }

    public mutating func toggle(_ id: PaneID) {
        if panes.contains(id) { panes.removeAll { $0 == id } } else { panes.append(id) }
    }

    public mutating func clear() { panes = [] }

    public func offersMenu(for id: PaneID) -> Bool { panes.count >= 2 && panes.contains(id) }
}

extension WorkspaceTab {
    public var shownIDs: [PaneID]? { paneIDs ?? pickedPaneIDs }
}

extension WorkspaceDocument {
    public mutating func openPanesTogether(_ ids: [PaneID]) {
        var seen = Set<PaneID>()
        let known = ids.filter { pane($0) != nil && seen.insert($0).inserted }
        guard let first = known.first else { return }
        if workspace.activeTabID != nil { syncActiveTab() }
        for id in known {
            restorePane(id)
            restoreGrid(holding: id)
        }
        let owners = known.compactMap { pane($0)?.project.id }
        let open = owners.enumerated().filter { owners.firstIndex(of: $0.element) == $0.offset }.map(\.element)
        let snapshot = WorkspaceSnapshot(openProjectIDs: open, focusedPaneID: first,
                                         selectedProjectID: pane(first)?.project.id, flat: true)
        var tab = WorkspaceTab(kind: .composition, snapshot: snapshot)
        tab.pickedPaneIDs = known
        navigate(to: tab, adding: true)
    }

    public mutating func addPanesToCurrent(_ ids: [PaneID]) {
        if let index = workspace.tabs.firstIndex(where: { $0.id == workspace.activeTabID }),
           let picked = workspace.tabs[index].pickedPaneIDs {
            addPanes(ids, toPicked: picked, at: index)
            return
        }
        for id in ids {
            guard let (project, _) = pane(id) else { continue }
            addWebProject(project.id)
            focusWebPane(id)
        }
    }

    private mutating func addPanes(_ ids: [PaneID], toPicked picked: [PaneID], at index: Int) {
        let added = ids.filter { pane($0) != nil && !picked.contains($0) }
        guard let last = added.last else { return }
        workspace.tabs[index].pickedPaneIDs = picked + added
        for id in added {
            restorePane(id)
            restoreGrid(holding: id)
            if let owner = pane(id)?.project.id, !workspace.openProjectIDs.contains(owner) {
                workspace.openProjectIDs.append(owner)
            }
        }
        workspace.focusedPaneID = last
        workspace.selectedProjectID = pane(last)?.project.id
        syncActiveTab()
    }
}
