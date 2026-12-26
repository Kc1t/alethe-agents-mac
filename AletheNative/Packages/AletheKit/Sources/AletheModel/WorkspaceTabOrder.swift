import Foundation

public enum WorkspaceTabOrder {
    public static func move(_ tabs: [WorkspaceTab], id: WorkspaceTabID, to index: Int) -> [WorkspaceTab] {
        guard let from = tabs.firstIndex(where: { $0.id == id }) else { return tabs }
        let pinnedCount = tabs.filter(\.pinned).count
        let lower = tabs[from].pinned ? 0 : pinnedCount
        let upper = tabs[from].pinned ? pinnedCount - 1 : tabs.count - 1
        let target = min(max(index, lower), upper)
        guard target != from else { return tabs }
        var next = tabs
        let moved = next.remove(at: from)
        next.insert(moved, at: target)
        return next
    }

    public static func placeOpened(_ tabs: [WorkspaceTab], _ tab: WorkspaceTab) -> [WorkspaceTab] {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return tabs + [tab] }
        var next = tabs
        next[index] = tab
        return next
    }

    public static func tabToDrop(_ tabs: [WorkspaceTab], history: [WorkspaceHistoryEntry],
                                 keeping keep: WorkspaceTabID) -> WorkspaceTab? {
        var lastVisit: [WorkspaceTabID: Int] = [:]
        for (index, entry) in history.enumerated() { lastVisit[entry.tabID] = index }
        let others = tabs.filter { $0.id != keep }
        func oldest(_ candidates: [WorkspaceTab]) -> WorkspaceTab? {
            candidates.reduce(WorkspaceTab?.none) { best, tab in
                guard let best else { return tab }
                return (lastVisit[tab.id] ?? -1) < (lastVisit[best.id] ?? -1) ? tab : best
            }
        }
        return oldest(others.filter { !$0.pinned }) ?? oldest(others)
    }

    public static func label(_ customLabel: String?) -> String? {
        customLabel.flatMap { name in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
    }
}

extension WorkspaceDocument {
    public mutating func renameWorkspaceTab(_ id: WorkspaceTabID, to name: String) {
        guard let index = workspace.tabs.firstIndex(where: { $0.id == id }) else { return }
        let customLabel = WorkspaceTabOrder.label(name)
        guard customLabel != workspace.tabs[index].customLabel else { return }
        workspace.tabs[index].customLabel = customLabel
        workspace.tabs[index].updatedAt = Date()
    }
}
