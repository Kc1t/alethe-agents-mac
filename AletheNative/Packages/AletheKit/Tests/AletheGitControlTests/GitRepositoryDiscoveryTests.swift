@testable import AletheGit
@testable import AletheGitControl
import Foundation
import Testing

struct DiscoveryFolder {
    static let runner = GitRunner(environment: [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
    ])

    let url: URL

    init() throws {
        let made = FileManager.default.temporaryDirectory
            .appending(path: "alethe-discover-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
        url = URL(filePath: made.path(percentEncoded: false), directoryHint: .isDirectory).resolvingSymlinksInPath()
    }

    func folder(_ path: String) throws -> URL {
        let target = url.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        return target
    }

    func fakeRepository(_ path: String) throws {
        _ = try folder(path + "/.git")
    }

    @discardableResult
    func git(_ path: String, _ arguments: String...) async throws -> String {
        let directory = try folder(path)
        let identity = ["-c", "user.name=Alethe Test", "-c", "user.email=test@alethe.local",
                        "-c", "commit.gpgsign=false", "-c", "protocol.file.allow=always"]
        return try await Self.runner.run(identity + arguments, in: directory).text
    }

    func repository(_ path: String, commit: Bool = false) async throws {
        try await git(path, "init", "-b", "main")
        guard commit else { return }
        let readme = try folder(path).appending(path: "README.md")
        try "hello\n".write(to: readme, atomically: true, encoding: .utf8)
        try await git(path, "add", "-A")
        try await git(path, "commit", "-m", "initial")
    }

    func discover(_ path: String = "",
                  runner: GitRunner = DiscoveryFolder.runner) async throws -> [DiscoveredRepository] {
        let target = path.isEmpty ? url : url.appending(path: path, directoryHint: .isDirectory)
        return try await GitRepositoryDiscovery.discover(target, runner: runner)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}

@Suite struct GitRepositoryDiscoveryTests {
    @Test func findsNestedRepositoriesInSortedOrderUpToThreeLevels() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try await base.repository("libs/core")
        try await base.repository("app")
        try await base.repository("a/b/c")
        try await base.repository("a/b/c2/deep")
        let found = try await base.discover()
        #expect(found.map(\.relative) == ["a/b/c", "app", "libs/core"])
        #expect(found.map(\.name) == ["c", "app", "core"])
        #expect(found.first?.root.lastPathComponent == "c")
    }

    @Test func skipsHiddenAndDependencyFolders() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try await base.repository("app")
        try await base.repository("node_modules/dep")
        try await base.repository(".cache/x")
        let skipped = ["target", "dist", "build", "out", "vendor", "venv", "__pycache__", "Pods", "bin", "obj"]
        for name in skipped { try base.fakeRepository(name + "/inner") }
        try base.fakeRepository("app/node_modules/pkg")
        let found = try await base.discover()
        #expect(found.map(\.relative) == ["app"])
    }

    @Test func folderWithGitFolderCountsWithoutRunningGit() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try base.fakeRepository("one")
        try base.fakeRepository("two/three")
        #expect(GitRepositoryDiscovery.nested(in: base.url).map(\.lastPathComponent) == ["one", "three"])
    }

    @Test func keepsWalkingInsideARepository() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try await base.repository("app")
        try await base.repository("app/plugins/extra")
        let found = try await base.discover()
        #expect(found.map(\.relative) == ["app", "app/plugins/extra"])
    }

    @Test func listsTheEnclosingRepositoryFirst() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try await base.repository("outer", commit: true)
        try await base.repository("outer/packages/web/inner")
        let found = try await base.discover("outer/packages")
        #expect(found.map(\.name) == ["outer", "inner"])
        #expect(found.map(\.relative) == ["", "web/inner"])
        let outer = try #require(found.first)
        #expect(outer.root.path == GitRepositoryDiscovery.canonical(base.url.appending(path: "outer")).path)
    }

    @Test func folderThatIsARepositoryComesFirstWithAnEmptyRelativePath() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try await base.repository("", commit: true)
        try await base.repository("tools/cli")
        let found = try await base.discover()
        #expect(found.map(\.relative) == ["", "tools/cli"])
        #expect(found.count == 2)
    }

    @Test func findsASubmoduleAndALinkedWorktree() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try await base.repository("source", commit: true)
        try await base.repository("main", commit: true)
        let source = base.url.appending(path: "source").path(percentEncoded: false)
        try await base.git("main", "submodule", "add", source, "modules/lib")
        try await base.git("main", "worktree", "add", "-b", "feature", "trees/feature")
        let found = try await base.discover("main")
        #expect(found.map(\.relative) == ["", "modules/lib", "trees/feature"])
        let gitFile = base.url.appending(path: "main/modules/lib/.git").path
        var isDirectory: ObjCBool = true
        #expect(FileManager.default.fileExists(atPath: gitFile, isDirectory: &isDirectory) && !isDirectory.boolValue)
    }

    @Test func doesNotFollowSymbolicLinks() async throws {
        let base = try DiscoveryFolder()
        let elsewhere = try DiscoveryFolder()
        defer { base.remove(); elsewhere.remove() }
        try await elsewhere.repository("target-repo")
        try await base.repository("real")
        try FileManager.default.createSymbolicLink(
            at: base.url.appending(path: "linked"), withDestinationURL: elsewhere.url.appending(path: "target-repo"))
        let found = try await base.discover()
        #expect(found.map(\.relative) == ["real"])
    }

    @Test func stopsAtFortyRepositories() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        for index in 0..<45 { try base.fakeRepository("repo" + (index < 10 ? "0" : "") + "\(index)") }
        let found = try await base.discover()
        #expect(found.count == 40)
        #expect(found.first?.relative == "repo00")
        #expect(found.last?.relative == "repo39")
    }

    @Test func missingOrEmptyFolderFindsNothing() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        #expect(try await base.discover().isEmpty)
        #expect(try await base.discover("does-not-exist").isEmpty)
    }

    @Test func missingGitIsReportedInsteadOfAnEmptyFolder() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        let noGit = GitRunner(executable: nil)
        await #expect(throws: GitError.gitMissing) { try await base.discover(runner: noGit) }
        try base.fakeRepository("api")
        #expect(try await base.discover(runner: noGit).map(\.relative) == ["api"])
    }

    @Test func countsEachChangedPathOnce() {
        func entry(_ path: String, _ kind: GitStatusEntry.Kind = .ordinary,
                   index: GitChange? = nil, worktree: GitChange? = nil) -> GitStatusEntry {
            GitStatusEntry(kind: kind, path: path, originalPath: nil, index: index, worktree: worktree, submodule: nil)
        }
        let status = GitStatus(branch: GitBranchStatus(head: "main"), entries: [
            entry("both.txt", index: .modified, worktree: .modified),
            entry("new.txt", .untracked),
            entry("clash.txt", .unmerged, index: .unmerged, worktree: .unmerged),
            entry("build.log", .ignored),
        ])
        #expect(GitRepositoryDiscovery.changeCount(status) == 3)
        #expect(GitRepositoryDiscovery.changeCount(GitStatus(branch: GitBranchStatus(), entries: [])) == 0)
    }
}
