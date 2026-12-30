import Foundation

extension Pane {
    public var isMinimized: Bool { minimized == true }

    public var canMinimize: Bool { content.isTerminal || content.chatConversationId != nil }
}

extension WorkspaceDocument {
    public var minimizedPaneIDs: Set<PaneID> {
        Set(projects.flatMap(\.panes).filter(\.isMinimized).map(\.id))
    }

    @discardableResult
    public mutating func minimizePane(_ id: PaneID) -> PaneID? {
        guard let (project, pane) = pane(id), pane.canMinimize, !pane.isMinimized else { return nil }
        let wasFocused = workspace.focusedPaneID == id
        let order = project.visiblePanes
        let slot = order.firstIndex { $0.id == id } ?? 0
        updatePane(id) { $0.minimized = true }
        updateProject(project.id) { $0.dropFromPaneGroups(id) }
        if workspace.isolatedPaneID == id { workspace.isolatedPaneID = nil }
        guard wasFocused else { return nil }
        let remaining = order.filter { $0.id != id }
        let next = Self.nearestFirst(remaining.count, around: slot).map { remaining[$0] }
            .first { $0.content.isTerminal && !$0.isDisabled }?.id
        workspace.focusedPaneID = next ?? remaining.first?.id
        return workspace.focusedPaneID
    }

    public mutating func restorePane(_ id: PaneID) {
        guard pane(id)?.pane.isMinimized == true else { return }
        updatePane(id) { $0.minimized = nil }
    }
}

extension Project {
    mutating func dropFromPaneGroups(_ id: PaneID) {
        guard paneGroups?.contains(where: { $0.paneIds.contains(id) }) == true else { return }
        paneGroups = paneGroups?.compactMap { group in
            var next = group
            next.paneIds.removeAll { $0 == id }
            return next.paneIds.count >= 2 ? next : nil
        }
    }
}
