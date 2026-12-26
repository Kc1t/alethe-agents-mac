import Foundation

extension WorkspaceDocument {
    public func projectsInSidebarOrder(hiding hiddenGroups: Set<GroupID> = []) -> [ProjectID] {
        var pending = sidebarChildren(of: nil)
        var visited = Set<GroupID>()
        var ordered: [ProjectID] = []
        while !pending.isEmpty {
            let child = pending.removeFirst()
            if case .group(let id) = child {
                guard !hiddenGroups.contains(id), visited.insert(id).inserted else { continue }
                pending.insert(contentsOf: sidebarChildren(of: id), at: 0)
            } else if case .project(let id) = child, listsInSidebar(id), !ordered.contains(id) {
                ordered.append(id)
            }
        }
        return ordered
    }

    private func listsInSidebar(_ id: ProjectID) -> Bool {
        guard let project = project(id) else { return false }
        return project.hidden != true && project.archived != true
    }
}
