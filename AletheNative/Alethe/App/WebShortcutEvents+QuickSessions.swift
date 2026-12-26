import AletheModel
import AppKit

extension WebShortcutEvents.ShortcutView {
    static let backquoteKeys: Set<UInt16> = [50, 10]

    func quickSession(_ event: NSEvent, workspace: WorkspaceModel, environment: AppEnvironment) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if flags == [.control, .shift], Self.backquoteKeys.contains(event.keyCode) {
            openQuickShell(workspace: workspace, environment: environment)
            return true
        }
        guard flags == [.command, .shift] || flags == [.control, .shift],
              event.charactersIgnoringModifiers?.lowercased() == "d",
              let focused = workspace.document.workspace.focusedPaneID else { return false }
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
