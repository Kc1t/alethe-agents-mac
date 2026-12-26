import Foundation

public struct WebPaneClose: Equatable, Sendable {
    public let closed: PaneID
    public let focused: PaneID?
}

extension WorkspaceDocument {
    public var focusedWebPaneOnScreen: PaneID? {
        guard let id = workspace.focusedPaneID, pane(id) != nil, webPaneIsVisible(id) else { return nil }
        return id
    }

    @discardableResult
    public mutating func closeFocusedWebPane() -> WebPaneClose? {
        guard let closed = focusedWebPaneOnScreen, let (project, _) = pane(closed) else { return nil }
        let slot = webPanesOnScreen(in: project.id).firstIndex { $0.id == closed } ?? 0
        closePane(closed)
        let next = webPane(replacingSlot: slot, in: project.id)
        if let next { focusWebPane(next) }
        return WebPaneClose(closed: closed, focused: next)
    }

    private func webPanesOnScreen(in projectID: ProjectID) -> [Pane] {
        guard !workspace.collapsedProjectIDs.contains(projectID),
              workspace.fullscreenProjectID.map({ $0 == projectID }) ?? true else { return [] }
        return project(projectID)?.visiblePanes.filter { webPaneIsVisible($0.id) } ?? []
    }

    private func webPane(replacingSlot slot: Int, in projectID: ProjectID) -> PaneID? {
        let remaining = webPanesOnScreen(in: projectID)
        let nearest = Self.nearestFirst(remaining.count, around: slot).map { remaining[$0] }
        let neighbour = nearest.first(where: Self.takesFocus)
        if let neighbour { return neighbour.id }
        return workspace.openProjectIDs.flatMap(webPanesOnScreen(in:)).first(where: Self.takesFocus)?.id
    }

    private static func takesFocus(_ pane: Pane) -> Bool {
        pane.content.isTerminal && !pane.isDisabled
    }

    static func nearestFirst(_ count: Int, around slot: Int) -> [Int] {
        guard count > 0 else { return [] }
        let start = min(max(slot, 0), count - 1)
        return (0..<count).sorted { left, right in
            let leftDistance = abs(left - start)
            let rightDistance = abs(right - start)
            return leftDistance == rightDistance ? left < right : leftDistance < rightDistance
        }
    }
}
