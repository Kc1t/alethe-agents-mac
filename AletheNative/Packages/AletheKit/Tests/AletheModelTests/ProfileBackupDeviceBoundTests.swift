@testable import AletheModel
import Foundation
import Testing

@Suite struct ProfileBackupDeviceBoundTests {
    private let root: URL
    private let locations: DataLocations
    private let profile = ProfileID(rawValue: "main")
    private let deviceBound = [
        "browser-session/Default/Cookies", "speech-models/base.bin", "tools/9router/bin/9router",
        "config-backups/claude/settings.json", "mcp/backups/claude.json", "cloud_sync.json", "sync-state.json",
        "spotify_tokens.json",
    ]

    init() {
        root = FileManager.default.temporaryDirectory
            .appending(path: "alethe-device-bound-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        locations = DataLocations(root: root)
    }

    private func write(_ text: String, _ relative: String, in folder: URL) throws {
        let url = folder.appending(path: relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ relative: String, in folder: URL) -> String? {
        (try? Data(contentsOf: folder.appending(path: relative))).flatMap { String(bytes: $0, encoding: .utf8) }
    }

    private func seedProfile(marking text: String, in folder: URL, terminals: Int = 1) throws {
        var document = WorkspaceDocument.initial
        let project = document.addProject(name: "alpha", folder: "/tmp/a")
        for _ in 0..<terminals { document.addPane(to: project, tab: PaneTab(agent: "claude")) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try encoder.encode(document).write(to: folder.appending(path: "workspace.json"))
        try write("output", "scrollback/tab.bin", in: folder)
        for path in deviceBound { try write(text, path, in: folder) }
    }

    private func deviceBoundRoot(of path: String) -> String {
        guard !path.hasPrefix("mcp/") else { return "mcp/backups" }
        return path.split(separator: "/").first.map(String.init) ?? path
    }

    @Test func exportLeavesOutWhatBelongsToThisComputer() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = locations.profileDirectory(profile)
        try seedProfile(marking: "secret", in: folder)
        let archive = root.appending(path: "exports/backup.zip")
        try ProfileBackup.export(folder, to: archive, profileName: "Work")

        let entries = try ProfileBackup.entries(of: archive)
        #expect(entries.contains("workspace.json") && entries.contains("scrollback/tab.bin"))
        for path in deviceBound {
            let top = deviceBoundRoot(of: path)
            #expect(!entries.contains { $0 == top || $0.hasPrefix(top + "/") }, "\(top) stays out of the archive")
        }
    }

    @Test func importIgnoresTheArchiveCopiesAndKeepsTheLocalOnes() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let other = root.appending(path: "other-computer", directoryHint: .isDirectory)
        try seedProfile(marking: "from-archive", in: other, terminals: 2)
        let archive = root.appending(path: "other.zip")
        try ProfileBackup.run("/usr/bin/ditto", ["-c", "-k", "--norsrc", other.path, archive.path])

        let folder = locations.profileDirectory(profile)
        try seedProfile(marking: "local", in: folder)
        let staged = try ProfileBackup.stage(archive, into: locations.importStaging.appending(path: "one"))
        for path in deviceBound {
            #expect(!FileManager.default.fileExists(atPath: staged.folder.appending(path: path).path),
                    "\(path) is not staged")
        }

        try DataMaintenance.schedule(.importProfile(profile, stagedFolder: staged.folder.path), in: locations)
        try DataMaintenance.applyPending(in: locations)
        #expect(ProfileFiles.counts(ofWorkspaceAt: locations.workspace(profile)) == (1, 2))
        for path in deviceBound {
            #expect(read(path, in: folder) == "local", "\(path) keeps this computer's copy")
        }
    }

    @Test func deviceBoundPathsFollowUpstream() {
        #expect(ProfileFiles.isDeviceBound(relativePath: "browser-session"))
        #expect(ProfileFiles.isDeviceBound(relativePath: "Browser-Session/Default/Cookies"))
        #expect(ProfileFiles.isDeviceBound(relativePath: "mcp/backups/x.json"))
        #expect(ProfileFiles.isDeviceBound(relativePath: "SYNC-STATE.json"))
        #expect(ProfileFiles.isDeviceBound(relativePath: "spotify_tokens.json"))
        #expect(!ProfileFiles.isDeviceBound(relativePath: "projects/spotify_tokens.json"))
        #expect(!ProfileFiles.isDeviceBound(relativePath: "mcp/servers.json"))
        #expect(!ProfileFiles.isDeviceBound(relativePath: "scrollback/tools.bin"))
        #expect(!ProfileFiles.isDeviceBound(relativePath: "workspace.json"))
    }
}
