import AletheModel
import AppKit

extension TerminalRegistry.State {
    var exitCode: Int32? {
        if case .exited(let code) = self { return code }
        if case .exitedImmediately(let code) = self { return code }
        return nil
    }
}

extension TerminalRegistry {
    func isInFront(_ tab: TabID) -> Bool {
        guard NSApp.isActive, let document = hookEnvironment?.workspace?.document,
              let pane = document.workspace.focusedPaneID else { return false }
        return document.pane(pane)?.pane.activeTab?.id == tab
    }
}
