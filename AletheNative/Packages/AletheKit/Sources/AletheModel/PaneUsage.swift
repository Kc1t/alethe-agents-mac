import Foundation

extension WorkspaceDocument {
    public static let paneUsageRefreshMilliseconds: Double = 30_000

    public mutating func markPaneUsed(_ id: PaneID, at now: Date = Date()) {
        guard let (_, pane) = pane(id) else { return }
        let stamp = (now.timeIntervalSince1970 * 1000).rounded()
        let newestOther = projects.flatMap(\.panes).filter { $0.id != id }.compactMap(\.lastUsedAt).max() ?? 0
        if let last = pane.lastUsedAt, last > 0, stamp >= last,
           stamp - last < Self.paneUsageRefreshMilliseconds, newestOther < last { return }
        updatePane(id) { $0.lastUsedAt = stamp }
    }
}
