@testable import AletheModel
import Foundation
import Testing

@Suite struct SidebarRootOrderTests {
    @Test func rootOrderPlacesGroupsAmongProjectsAndEachKindKeepsItsOrder() {
        let groups = [GroupID(rawValue: "g1"), GroupID(rawValue: "g2")]
        let projects = [ProjectID(rawValue: "p1"), ProjectID(rawValue: "p2"), ProjectID(rawValue: "p3")]
        let items = SidebarRootOrder.items(groups: groups, projects: projects,
                                           rootOrder: ["project:p2", "group:g2", "project:gone", "bad", "project:p2"])
        #expect(items == [.project(projects[1]), .group(groups[1]), .group(groups[0]), .project(projects[0]),
                          .project(projects[2])])
        #expect(SidebarRootOrder.items(groups: groups, projects: projects, rootOrder: nil)
            == groups.map(SidebarChild.group) + projects.map(SidebarChild.project))
    }

    @Test func movingAGroupBelowAProjectStoresTheRootOrder() throws {
        var doc = WorkspaceDocument()
        let group = doc.addGroup(name: "Work")
        let first = doc.addProject(name: "First", folder: "/first")
        let second = doc.addProject(name: "Second", folder: "/second")
        doc.place(.group(group), in: nil, before: .project(second))
        #expect(doc.sidebarChildren(of: nil) == [.project(first), .group(group), .project(second)])
        #expect(doc.rootOrder == ["project:" + first.rawValue, "group:" + group.rawValue, "project:" + second.rawValue])
        #expect(doc.projectsInSidebarOrder() == [first, second])
        doc.place(.group(group), in: nil, before: .project(first))
        #expect(doc.rootOrder == nil)
    }

    @Test func rootOrderRoundTripsAndStaysOptional() throws {
        var doc = WorkspaceDocument()
        let plain = String(data: try JSONEncoder().encode(doc), encoding: .utf8) ?? ""
        #expect(!plain.contains("rootOrder"))
        doc.rootOrder = ["group:g1", "project:p1"]
        let decoded = try JSONDecoder().decode(WorkspaceDocument.self, from: JSONEncoder().encode(doc))
        #expect(decoded.rootOrder == doc.rootOrder)
    }
}
