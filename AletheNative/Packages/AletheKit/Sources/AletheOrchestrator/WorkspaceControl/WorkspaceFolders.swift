import AletheIntegrations
import Foundation

public struct WorkspaceFolders: Sendable {
    static let entryLimit = 300
    static let fileByteLimit = 2 * 1024 * 1024
    static let textByteLimit = 200 * 1024
    static let defaultLines = 400
    static let maximumLines = 2_000
    private static let privateFolders: Set<String> = [".ssh", ".aws", ".gnupg"]
    private static let privateNames: Set<String> = [".npmrc", ".netrc", ".git-credentials", ".credentials.json"]
    private static let codexLogin = [".codex", "auth.json"]
    private static let aletheData = "com.kc1t.alethe"
    private static let privatePrefixes = [".env", "id_rsa", "id_ed25519", "id_ecdsa"]
    private static let privateSuffixes = [".pem", ".key", ".p12", ".pfx"]

    let home: String
    let projects: [String]

    public init(home: String = NSHomeDirectory(), projects: [String]) {
        self.home = Self.resolved(home)
        self.projects = projects.map(Self.resolved)
    }

    static func expanded(_ path: String) -> String {
        path == "~" || path.hasPrefix("~/") ? NSHomeDirectory() + path.dropFirst() : path
    }

    static func absolute(_ path: String) throws -> String {
        let path = expanded(path)
        guard path.hasPrefix("/") else { throw OrchestratorToolError("pass an absolute path, not \(path)") }
        return "/" + URL(filePath: path).standardized.pathComponents.filter { $0 != "/" }.joined(separator: "/")
    }

    static func isPrivate(_ path: String) -> Bool {
        let components = path.lowercased().split(separator: "/").map(String.init)
        guard let name = components.last else { return false }
        return !privateFolders.isDisjoint(with: components) || privateNames.contains(name)
            || components.contains { $0.hasPrefix(aletheData) } || components.suffix(2) == codexLogin[...]
            || privatePrefixes.contains(where: name.hasPrefix) || privateSuffixes.contains(where: name.hasSuffix)
    }

    func mayBeProject(_ folder: String) -> Bool {
        let folder = Self.resolved(folder)
        return projects.contains { $0.caseInsensitiveCompare(folder) == .orderedSame }
            || !(folder == "/" || Self.contains(home, in: folder))
    }

    func list(_ folder: String?) throws -> OrderedJSON {
        let path = Self.resolved(try folder.map(Self.absolute) ?? home)
        guard Self.isFolder(path) else { throw OrchestratorToolError("there is no folder at \(path)") }
        let url = URL(filePath: path, directoryHint: .isDirectory)
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
        let manager = FileManager.default
        guard let found = try? manager.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys)) else {
            throw OrchestratorToolError("that folder cannot be read")
        }
        let entries = found.filter { !$0.lastPathComponent.hasPrefix(".") }.map { Self.entry($0, keys: keys) }
            .sorted { ($0.isFolder ? 0 : 1, $0.name.lowercased()) < ($1.isFolder ? 0 : 1, $1.name.lowercased()) }
        var reply: OrderedJSONObject = ["folder": .string(path)]
        reply["entries"] = .array(entries.prefix(Self.entryLimit).map(\.json))
        reply["truncated"] = entries.count > Self.entryLimit ? true : nil
        return .object(reply)
    }

    @discardableResult
    func create(_ folder: String) throws -> (path: String, created: Bool) {
        let path = try Self.absolute(folder)
        if Self.isFolder(path) { return (path, false) }
        guard !FileManager.default.fileExists(atPath: path) else { throw OrchestratorToolError("there is a file at \(path)") }
        let (existing, added) = Self.split(path)
        let parents = projects.map { URL(filePath: $0).deletingLastPathComponent().path }.filter { $0 != "/" }
        guard ([home] + projects + parents).contains(where: { Self.contains(existing, in: $0) }) else {
            throw OrchestratorToolError("folders can only be created in the home folder, in a project or beside one")
        }
        guard !added.contains(where: { $0.hasPrefix(".") }) else {
            throw OrchestratorToolError("a folder name cannot start with a dot")
        }
        let target = added.reduce(URL(filePath: existing)) { $0.appending(path: $1) }
        do {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        } catch {
            throw OrchestratorToolError("that folder could not be created: \(error.localizedDescription)")
        }
        return (target.path, true)
    }

    func read(_ file: String, line: Int?, lines: Int?) throws -> OrderedJSON {
        let path = Self.resolved(try Self.absolute(file))
        guard projects.contains(where: { Self.contains(path, in: $0) }) else {
            throw OrchestratorToolError("only files inside a project open in Alethe can be read")
        }
        guard !Self.isPrivate(path) else {
            throw OrchestratorToolError("that file may hold credentials, so it is not read")
        }
        guard let size = try? URL(filePath: path).resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              size.isRegularFile == true else { throw OrchestratorToolError("there is no file at \(path)") }
        guard (size.fileSize ?? 0) <= Self.fileByteLimit else { throw OrchestratorToolError("that file is over 2 MB") }
        guard let data = try? Data(contentsOf: URL(filePath: path)),
              let text = String(data: data, encoding: .utf8) else {
            throw OrchestratorToolError("that file is not text")
        }
        let all = text.split(separator: "\n", omittingEmptySubsequences: false)
        let first = min(max(line ?? 1, 1), all.count)
        let count = min(max(lines ?? Self.defaultLines, 1), Self.maximumLines)
        let fitting = Self.fitting(all[(first - 1)...].prefix(count))
        let shown = fitting.isEmpty ? [all[first - 1].prefix(Self.textByteLimit / 4)] : fitting
        let next = first + shown.count
        var reply: OrderedJSONObject = ["file": .string(path), "text": .string(shown.joined(separator: "\n"))]
        reply["line"] = .integer(first)
        reply["totalLines"] = .integer(all.count)
        reply["nextLine"] = next <= all.count ? .integer(next) : nil
        return .object(reply)
    }
}

extension WorkspaceFolders {
    private struct Entry {
        var name: String
        var isFolder: Bool
        var bytes: Int?

        var json: OrderedJSON {
            var object: OrderedJSONObject = ["name": .string(name), "kind": isFolder ? "folder" : "file"]
            object["bytes"] = isFolder ? nil : bytes.map { .integer($0) }
            return .object(object)
        }
    }

    private static func entry(_ url: URL, keys: Set<URLResourceKey>) -> Entry {
        let values = try? url.resourceValues(forKeys: keys)
        return Entry(name: url.lastPathComponent, isFolder: values?.isDirectory == true || isFolder(url.path),
                     bytes: values?.fileSize)
    }

    private static func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    static func resolved(_ path: String) -> String {
        URL(filePath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }

    static func contains(_ path: String, in folder: String) -> Bool {
        let path = path.lowercased(), folder = folder.lowercased()
        return path == folder || path.hasPrefix(folder.hasSuffix("/") ? folder : folder + "/")
    }

    private static func split(_ path: String) -> (existing: String, added: [String]) {
        var url = URL(filePath: path)
        var added: [String] = []
        while !isFolder(url.path), url.path != "/" {
            added.insert(url.lastPathComponent, at: 0)
            url.deleteLastPathComponent()
        }
        return (resolved(url.path), added)
    }

    private static func fitting(_ lines: ArraySlice<Substring>) -> [Substring] {
        var bytes = 0
        return Array(lines.prefix { line in
            bytes += line.utf8.count + 1
            return bytes <= textByteLimit
        })
    }
}
