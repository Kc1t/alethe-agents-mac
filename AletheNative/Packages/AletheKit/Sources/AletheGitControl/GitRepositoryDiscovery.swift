import AletheGit
import Darwin
import Foundation

public struct DiscoveredRepository: Equatable, Hashable, Identifiable, Sendable {
    public var root: URL
    public var name: String
    public var relative: String

    public var id: String { root.path(percentEncoded: false) }

    public init(root: URL, name: String, relative: String) {
        self.root = root
        self.name = name
        self.relative = relative
    }
}

public enum GitRepositoryDiscovery {
    public static let maxDepth = 3
    public static let maxRepositories = 40
    public static let countedRepositories = 12
    public static let countInterval: Duration = .seconds(30)
    public static let skippedFolders: Set<String> = [
        "node_modules", "target", "dist", "build", "out", "vendor", "venv", "__pycache__", "Pods", "bin", "obj",
    ]

    public static func discover(_ folder: URL,
                                runner: GitRunner = GitRunner()) async throws(GitError) -> [DiscoveredRepository] {
        let base = canonical(folder)
        guard isDirectory(base) else { return [] }
        var roots: [URL] = []
        var failure: GitError?
        do {
            let enclosing = try await GitRepository.discover(base, runner: runner)
            roots.append(canonical(enclosing))
        } catch let error as GitError where error != .notARepository {
            failure = error
        } catch {}
        let nested = await Task.detached(priority: .utility) { Self.nested(in: base) }.value
        for root in nested.map(canonical) where !roots.contains(where: { $0.path == root.path }) {
            roots.append(root)
        }
        if roots.isEmpty, let failure { throw failure }
        return roots.map { repository($0, base: base) }
    }

    public static func nested(in base: URL) -> [URL] {
        var found: [URL] = []
        walk(base, depth: 1, into: &found)
        return found
    }

    public static func changeCount(_ status: GitStatus) -> Int {
        Set(status.entries.filter { $0.kind != .ignored }.map(\.path)).count
    }

    static func skipped(_ name: String) -> Bool {
        name.hasPrefix(".") || skippedFolders.contains(name)
    }

    static func canonical(_ url: URL) -> URL {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        guard let resolved = realpath(path, nil) else { return URL(filePath: path, directoryHint: .isDirectory) }
        defer { free(resolved) }
        return URL(filePath: String(cString: resolved), directoryHint: .isDirectory)
    }

    private static func walk(_ directory: URL, depth: Int, into found: inout [URL]) {
        guard depth <= maxDepth, found.count < maxRepositories else { return }
        for child in children(of: directory) {
            guard found.count < maxRepositories else { return }
            if FileManager.default.fileExists(atPath: child.appending(path: ".git").path(percentEncoded: false)) {
                found.append(child)
            }
            walk(child, depth: depth + 1, into: &found)
        }
    }

    private static func children(of directory: URL) -> [URL] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys), options: [])) ?? []
        return entries
            .filter { entry in
                guard !skipped(entry.lastPathComponent), let values = try? entry.resourceValues(forKeys: keys)
                else { return false }
                return values.isDirectory == true && values.isSymbolicLink != true
            }
            .map { URL(filePath: $0.path(percentEncoded: false), directoryHint: .isDirectory) }
            .sorted { $0.lastPathComponent.utf8.lexicographicallyPrecedes($1.lastPathComponent.utf8) }
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory)
            && isDirectory.boolValue
    }

    private static func repository(_ root: URL, base: URL) -> DiscoveredRepository {
        let rootParts = root.standardizedFileURL.pathComponents
        let baseParts = base.standardizedFileURL.pathComponents
        let inside = rootParts.count >= baseParts.count && Array(rootParts.prefix(baseParts.count)) == baseParts
        let relative = inside ? rootParts.dropFirst(baseParts.count).joined(separator: "/") : ""
        let name = root.lastPathComponent
        return DiscoveredRepository(root: root, name: name.isEmpty ? root.path(percentEncoded: false) : name,
                                    relative: relative)
    }
}
