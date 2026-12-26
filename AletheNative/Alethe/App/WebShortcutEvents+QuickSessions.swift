import AletheModel
import AppKit

extension WebShortcutEvents.ShortcutView {
    static let backquoteKey: UInt16 = 50

    func quickSession(_ event: NSEvent, workspace: WorkspaceModel, environment: AppEnvironment) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        let chord = flags == [.command, .shift] || flags == [.control, .shift]
        guard chord else { return false }
        if event.keyCode == Self.backquoteKey {
            openQuickShell(workspace: workspace, environment: environment)
            return true
        }
        guard event.charactersIgnoringModifiers?.lowercased() == "d" else { return false }
        guard let focused = workspace.document.workspace.focusedPaneID else { return true }
        workspace.update { $0.duplicatePane(focused) }
        environment.showingHome = false
        return true
    }

    private func openQuickShell(workspace: WorkspaceModel, environment: AppEnvironment) {
        guard let project = workspace.document.quickShellProject else {
            environment.notifier.post(title: String(localized: "quickShell.title"),
                                      body: String(localized: "quickShell.noProject"))
            return
        }
        workspace.update { $0.openQuickShell(in: project) }
        environment.showingHome = false
    }
}
