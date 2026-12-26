import AletheGit
import Foundation

public enum ProjectFileList {
    public static let limit = 20_000
    static let maxDepth = 12
    static let skippedFolders: Set<String> = [
        ".git", "node_modules", "target", "dist", "build", ".next", ".venv", "__pycache__", ".turbo", ".cache",
    ]
    private static let gitArguments = ["ls-files", "-co", "--exclude-standard", "-z"]

    public static func files(in root: URL, git: GitRunner = GitRunner()) async -> [String] {
        guard let output = try? await git.run(gitArguments, in: root) else { return walk(root) }
        return output.stdout.split(separator: 0).prefix(limit).compactMap { String(bytes: $0, encoding: .utf8) }
    }

    static func walk(_ root: URL) -> [String] {
        let base = root.resolvingSymlinksInPath().path(percentEncoded: false)
        let prefix = base.hasSuffix("/") ? base : base + "/"
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey]
        guard let entries = FileManager.default.enumerator(at: root.resolvingSymlinksInPath(),
                                                           includingPropertiesForKeys: keys) else { return [] }
        var files: [String] = []
        for case let url as URL in entries {
            guard files.count < limit else { break }
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.isDirectory == true {
                let skipped = skippedFolders.contains(url.lastPathComponent) || entries.level > maxDepth
                if skipped { entries.skipDescendants() }
                continue
            }
            let path = url.resolvingSymlinksInPath().path(percentEncoded: false)
            guard values?.isRegularFile == true, path.hasPrefix(prefix) else { continue }
            files.append(String(path.dropFirst(prefix.count)))
        }
        return files
    }
}
