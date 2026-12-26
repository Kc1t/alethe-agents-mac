import AletheModel
import Foundation

enum SidebarHiddenWork {
    static func panes(of project: Project, projectCollapsed: Bool, collapsedGrids: String) -> [Pane] {
        guard !projectCollapsed else { return project.panes }
        guard !project.namedGrids.isEmpty else { return [] }
        let collapsed = Set(collapsedGrids.split(separator: "|").map(String.init))
        let grids: [ProjectGridID?] = [nil] + project.openGrids.map { Optional($0.id) }
        let shown: [ProjectGridID?] = project.openGrids.isEmpty ? [nil] : grids.filter { grid in
            !collapsed.contains("\(project.id.rawValue):\(grid?.rawValue ?? "main")")
        }
        let visible = Set(shown.flatMap { project.panes(in: $0) }.map(\.id))
        return project.panes.filter { !visible.contains($0.id) }
    }
}
