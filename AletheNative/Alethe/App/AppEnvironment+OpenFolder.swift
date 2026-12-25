import AletheFoundation
import AletheIntegrations
import AletheModel
import AppKit
import Foundation

extension AppEnvironment {
    func openFolder(_ url: URL) {
        guard let workspace else {
            pendingFolders.append(url)
            return
        }
        let document = workspace.document
        let candidates = document.projects.map { (id: $0.id, folder: $0.folder) }
        let selected = document.workspace.selectedProjectID
        Task {
            let found: (folder: URL, project: ProjectID?)? = await Task.detached {
                guard let folder = CLILaunch.directory(for: url) else { return nil }
                return (folder, CLILaunch.match(folder: folder.path, in: candidates, preferred: selected))
            }.value
            guard let found else { return }
            if let project = found.project {
                self.workspace?.update { $0.open(project) }
                showingHome = false
            } else {
                editorRequest = .newProject(.ungrouped, folder: found.folder.path)
            }
            NSApp.activate()
        }
    }
}
