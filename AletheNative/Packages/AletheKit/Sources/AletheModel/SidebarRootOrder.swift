import Foundation

extension SidebarChild {
    public var rootOrderToken: String {
        if case .group(let id) = self { return "group:" + id.rawValue }
        if case .project(let id) = self { return "project:" + id.rawValue }
        return ""
    }

    init?(rootOrderToken token: String) {
        guard let split = token.firstIndex(of: ":"), split > token.startIndex else { return nil }
        let kind = token[..<split]
        let id = String(token[token.index(after: split)...])
        if kind == "group" {
            self = .group(GroupID(rawValue: id))
        } else if kind == "project" {
            self = .project(ProjectID(rawValue: id))
        } else {
            return nil
        }
    }
}

public enum SidebarRootOrder {
    public static func items(groups: [GroupID], projects: [ProjectID], rootOrder: [String]?) -> [SidebarChild] {
        let knownGroups = Set(groups), knownProjects = Set(projects)
        var placed = Set<SidebarChild>()
        var slotIsGroup: [Bool] = []
        for token in rootOrder ?? [] {
            guard let item = SidebarChild(rootOrderToken: token), !placed.contains(item) else { continue }
            if case .group(let id) = item, knownGroups.contains(id) {
                slotIsGroup.append(true)
            } else if case .project(let id) = item, knownProjects.contains(id) {
                slotIsGroup.append(false)
            } else {
                continue
            }
            placed.insert(item)
        }
        var groupQueue = groups.filter { placed.contains(.group($0)) }[...]
        var projectQueue = projects.filter { placed.contains(.project($0)) }[...]
        var ordered: [SidebarChild] = []
        for isGroup in slotIsGroup {
            if isGroup, let next = groupQueue.popFirst() {
                ordered.append(.group(next))
            } else if !isGroup, let next = projectQueue.popFirst() {
                ordered.append(.project(next))
            }
        }
        return ordered + groups.filter { !placed.contains(.group($0)) }.map(SidebarChild.group)
            + projects.filter { !placed.contains(.project($0)) }.map(SidebarChild.project)
    }
}
