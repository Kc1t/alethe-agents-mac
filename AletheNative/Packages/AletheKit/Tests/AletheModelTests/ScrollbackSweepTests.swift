@testable import AletheModel
import Foundation
import Testing

struct ScrollbackSweepTests {
    private let active = ProfileID(rawValue: "default")
    private let other = ProfileID(rawValue: "work")
    private let manager = FileManager.default

    private func locations() throws -> DataLocations {
        let root = FileManager.default.temporaryDirectory.appending(path: "sweep-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return DataLocations(root: root)
    }

    private func history(_ tab: String, in profile: ProfileID, of locations: DataLocations,
                         age: TimeInterval = 60) throws {
        let folder = locations.scrollback(profile)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "\(tab).bin")
        try Data("output".utf8).write(to: file)
        try manager.setAttributes([.modificationDate: Date().addingTimeInterval(-age)], ofItemAtPath: file.path)
    }

    private func names(in profile: ProfileID, of locations: DataLocations) -> Set<String> {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: locations.scrollback(profile).path)) ?? []
        return Set(files)
    }

    private func saveWorkspace(with tab: PaneTab, for profile: ProfileID, in locations: DataLocations) throws {
        var document = WorkspaceDocument()
        let project = document.addProject(name: "site", folder: "/site")
        _ = document.addPane(to: project, tab: tab)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try manager.createDirectory(at: locations.profileDirectory(profile), withIntermediateDirectories: true)
        try encoder.encode(document).write(to: locations.workspace(profile))
    }

    @Test func everyProfileLosesOnlyTheHistoryOfItsOwnDeletedTerminals() throws {
        let locations = try locations()
        let mine = PaneTab(agent: "claude")
        let theirs = PaneTab(agent: "codex")
        try saveWorkspace(with: theirs, for: other, in: locations)
        for tab in [mine.id.rawValue, theirs.id.rawValue, "gone"] {
            try history(tab, in: active, of: locations)
            try history(tab, in: other, of: locations)
        }
        ScrollbackSweep.run(in: locations, profiles: [active, other], active: active, activeTabs: [mine.id],
                            before: Date())
        #expect(names(in: active, of: locations) == ["\(mine.id.rawValue).bin"])
        #expect(names(in: other, of: locations) == ["\(theirs.id.rawValue).bin"])
    }

    @Test func nothingGoesWithoutAReadableWorkspaceOrAnyTerminal() throws {
        let locations = try locations()
        try history("gone", in: active, of: locations)
        try history("gone", in: other, of: locations)
        try manager.createDirectory(at: locations.profileDirectory(other), withIntermediateDirectories: true)
        try Data("{".utf8).write(to: locations.workspace(other))
        ScrollbackSweep.run(in: locations, profiles: [active, other], active: active, activeTabs: [], before: Date())
        #expect(names(in: active, of: locations) == ["gone.bin"])
        #expect(names(in: other, of: locations) == ["gone.bin"])
    }

    @Test func historyWrittenAfterTheAppOpenedStays() throws {
        let locations = try locations()
        let mine = PaneTab(agent: "claude")
        try history("new", in: active, of: locations, age: 0)
        ScrollbackSweep.run(in: locations, profiles: [active], active: active, activeTabs: [mine.id],
                            before: Date().addingTimeInterval(-30))
        #expect(names(in: active, of: locations) == ["new.bin"])
    }
}
