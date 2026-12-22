@testable import AletheIntegrations
import Foundation
import Testing

@Suite struct FolderTrustTests {
    private let base: URL
    private let home: McpHome
    private var config: URL { home.home.appending(path: ".claude.json") }
    private var trust: ClaudeFolderTrust {
        ClaudeFolderTrust(home: home, writer: ConfigFileWriter(backupRoot: base.appending(path: "backups")))
    }

    init() throws {
        let folder = "/private/tmp/alethe-trust-\(UUID().uuidString)"
        base = URL(filePath: folder, directoryHint: .isDirectory)
        home = McpHome(home: base.appending(path: "home", directoryHint: .isDirectory))
        try FileManager.default.createDirectory(at: home.home, withIntermediateDirectories: true)
    }

    private func make(_ path: String) throws -> String {
        let url = base.appending(path: path)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }

    private func trusted(_ path: String) -> TrustedFolders {
        TrustedFolders([base.appending(path: path).path], home: home.home.path)
    }

    @Test func aRepositoryIsTrustedAsAWholeAndAPlainFolderAlone() throws {
        _ = try make("work/app/.git")
        let inside = try make("work/app/src")
        let plain = try make("work/notes")
        #expect(trusted("work").folderToTrust(for: inside) == base.appending(path: "work/app").path)
        #expect(trusted("work").folderToTrust(for: plain) == plain)
    }

    @Test func nothingOutsideTheListIsTrusted() throws {
        let lookalike = try make("work-old/app")
        let outside = try make("other")
        _ = try make("work")
        try FileManager.default.createSymbolicLink(atPath: base.appending(path: "work/link").path,
                                                   withDestinationPath: outside)
        #expect(trusted("work").folderToTrust(for: lookalike) == nil)
        #expect(trusted("work").folderToTrust(for: base.appending(path: "work/link").path) == nil)
        #expect(trusted("work").folderToTrust(for: base.appending(path: "work/../other").path) == nil)
        #expect(TrustedFolders([]).folderToTrust(for: outside) == nil)
    }

    @Test func aRepositoryLargerThanTheListedFolderStillAsks() throws {
        _ = try make("big/.git")
        let part = try make("big/part")
        #expect(trusted("big/part").folderToTrust(for: part) == nil)
    }

    @Test func aWorktreeTrustsItsMainCheckoutOnlyWhenBothAreListed() throws {
        let admin = try make("work/app/.git/worktrees/fix")
        let worktree = try make("work/app-fix")
        try Data("../..\n".utf8).write(to: URL(filePath: admin + "/commondir"))
        try Data("gitdir: \(admin)\n".utf8).write(to: URL(filePath: worktree + "/.git"))
        #expect(trusted("work").folderToTrust(for: worktree) == base.appending(path: "work/app").path)
        #expect(trusted("work/app-fix").folderToTrust(for: worktree) == nil)
    }

    @Test func theHomeFolderAndWhatHoldsItAreTooBroad() throws {
        let projects = try make("home/projects")
        #expect(!TrustedFolders.canTrust("/", home: home.home.path))
        #expect(!TrustedFolders.canTrust(base.path, home: home.home.path))
        #expect(!TrustedFolders.canTrust(home.home.path, home: home.home.path))
        #expect(TrustedFolders.canTrust(projects, home: home.home.path))
        #expect(TrustedFolders([base.path], home: home.home.path).folderToTrust(for: projects) == nil)
    }

    @Test func acceptingKeepsEverythingElseInTheFile() throws {
        try Data(#"{"big":12345678901234567890,"projects":{"/a":{"allowedTools":["x"]}},"z":1}"#.utf8).write(to: config)
        #expect(trust.accept("/a"))
        #expect(trust.accept("/b"))
        let editor = try JSONConfigEditor(parsing: Data(contentsOf: config))
        #expect(editor.root.keys == ["big", "projects", "z"])
        #expect(editor.value(at: ["big"]) == .number("12345678901234567890"))
        #expect(editor.value(at: ["projects", "/a", "allowedTools"]) == .array([.string("x")]))
        #expect(editor.value(at: ["projects", "/a", "hasTrustDialogAccepted"]) == .bool(true))
        #expect(editor.value(at: ["projects", "/b", "hasTrustDialogAccepted"]) == .bool(true))
        #expect(!FileManager.default.fileExists(atPath: config.path + ".lock"))
    }

    @Test func aBusyMissingOrBrokenFileIsLeftAlone() throws {
        #expect(!trust.accept("/a"))
        #expect(!FileManager.default.fileExists(atPath: config.path))
        try Data("{ not json".utf8).write(to: config)
        #expect(!trust.accept("/a"))
        try Data("{}".utf8).write(to: config)
        _ = try make("home/.claude.json.lock")
        #expect(!trust.accept("/a"))
        #expect(try Data(contentsOf: config) == Data("{}".utf8))
        #expect(FileManager.default.fileExists(atPath: config.path + ".lock"))
    }

    @Test func aFolderRefusedInCodexStaysRefused() throws {
        _ = try make("home/.codex")
        try Data("[projects.\"/a\"]\ntrust_level = \"untrusted\"\n[projects.\"/b\"]\ntrust_level = \"trusted\"\n".utf8)
            .write(to: home.home.appending(path: ".codex/config.toml"))
        #expect(CodexFolderTrust.isRefused("/a", home: home))
        #expect(!CodexFolderTrust.isRefused("/b", home: home))
        #expect(!CodexFolderTrust.isRefused("/c", home: home))
    }
}
