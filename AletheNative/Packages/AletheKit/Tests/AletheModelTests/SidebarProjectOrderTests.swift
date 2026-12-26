@testable import AletheModel
import Foundation
import Testing

@Suite struct SidebarProjectOrderTests {
    @Test func followsTheSidebarNotTheStorageOrder() {
        var doc = WorkspaceDocument()
        let loose = doc.addProject(name: "Loose", folder: "/loose")
        let group = doc.addGroup(name: "Group")
        let inner = doc.addGroup(name: "Inner", parent: group)
        let first = doc.addProject(name: "First", folder: "/first", in: .group(group))
        let nested = doc.addProject(name: "Nested", folder: "/nested", in: .group(inner))
        #expect(doc.projects.map(\.id) == [loose, first, nested])
        #expect(doc.projectsInSidebarOrder() == [nested, first, loose])
    }

    @Test func respectsAGroupsOwnChildOrder() {
        var doc = WorkspaceDocument()
        let group = doc.addGroup(name: "Group")
        let inner = doc.addGroup(name: "Inner", parent: group)
        let first = doc.addProject(name: "First", folder: "/first", in: .group(group))
        let nested = doc.addProject(name: "Nested", folder: "/nested", in: .group(inner))
        doc.place(.group(inner), in: group, before: nil)
        #expect(doc.projectsInSidebarOrder() == [first, nested])
    }

    @Test func leavesOutHiddenArchivedAndHiddenGroupProjects() {
        var doc = WorkspaceDocument()
        let group = doc.addGroup(name: "Group")
        let grouped = doc.addProject(name: "Grouped", folder: "/grouped", in: .group(group))
        let hidden = doc.addProject(name: "Hidden", folder: "/hidden")
        let archived = doc.addProject(name: "Archived", folder: "/archived")
        let shown = doc.addProject(name: "Shown", folder: "/shown")
        doc.updateProject(hidden) { $0.hidden = true }
        doc.updateProject(archived) { $0.archived = true }
        #expect(doc.projectsInSidebarOrder() == [grouped, shown])
        #expect(doc.projectsInSidebarOrder(hiding: [group]) == [shown])
    }
}
