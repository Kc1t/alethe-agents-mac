import AletheModel
import AppKit

@MainActor
enum DescriptionPrompt {
    private static let size = NSSize(width: 420, height: 160)

    static func edit(_ projectID: ProjectID, grid: ProjectGridID? = nil, workspace: WorkspaceModel,
                     undoManager: UndoManager?) {
        guard let project = workspace.document.project(projectID) else { return }
        let named = grid.flatMap { id in project.namedGrids.first { $0.id == id } }
        let alert = NSAlert()
        alert.messageText = String(format: String(localized: "description.title"), named?.name ?? project.name)
        alert.informativeText = String(localized: "description.hint")
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(origin: .zero, size: size)
        let editor = scroll.documentView as? NSTextView
        editor?.string = (grid == nil ? project.description : named?.description) ?? ""
        editor?.font = .systemFont(ofSize: NSFont.systemFontSize)
        editor?.isRichText = false
        editor?.setAccessibilityIdentifier("description.text")
        alert.accessoryView = scroll
        alert.addButton(withTitle: String(localized: "description.save"))
        alert.addButton(withTitle: String(localized: "editor.cancel"))
        alert.window.initialFirstResponder = editor
        guard alert.runModal() == .alertFirstButtonReturn, let text = editor?.string else { return }
        workspace.update(undoManager: undoManager, actionName: String(localized: "description.menu")) {
            $0.describe(projectID, grid: grid, as: text)
        }
    }
}
