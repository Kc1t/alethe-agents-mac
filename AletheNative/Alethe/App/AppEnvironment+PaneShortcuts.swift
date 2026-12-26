import AletheModel
import AppKit

extension AppEnvironment {
    var blocksWebShortcuts: Bool { metrics.isWebInterface && hasModalOpen }

    var archivedSidebarGroups: Set<GroupID> {
        let stored = UserDefaults.standard.string(forKey: SidebarProjectVisibility.archivedGroupsKey) ?? "[]"
        let groups = workspace?.document.groups.map(\.id) ?? []
        return Set(groups.filter { SidebarProjectVisibility.containsGroup(stored, group: $0, profile: profileID) })
    }

    func closeFocusedWebPane() {
        guard let workspace, !blocksWebShortcuts else { return }
        var result: WebPaneClose?
        let undo = workspaceWindow?.undoManager
        workspace.update(undoManager: undo, actionName: String(localized: "undo.closeTerminal")) {
            result = $0.closeFocusedWebPane()
        }
        guard let focused = result?.focused, let tab = workspace.document.pane(focused)?.pane.activeTab else { return }
        terminals.markRead(tab.id)
        terminals.view(for: tab.id)?.focus()
    }
}
