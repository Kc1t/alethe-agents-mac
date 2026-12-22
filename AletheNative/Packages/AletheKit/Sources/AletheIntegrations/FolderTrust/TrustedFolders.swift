import Foundation

public struct TrustedFolders: Equatable, Sendable {
    private static let worktreePointer = "gitdir:"

    private let roots: [[String]]

    public init(_ folders: [String], home: String = NSHomeDirectory()) {
        roots = folders.filter { Self.canTrust($0, home: home) }.map(Self.components(of:))
    }

    public static func canTrust(_ folder: String, home: String = NSHomeDirectory()) -> Bool {
        !components(of: home).starts(with: components(of: folder))
    }

    public func folderToTrust(for directory: String) -> String? {
        guard !roots.isEmpty else { return nil }
        let folder = Self.resolved(directory)
        let target = Self.checkout(containing: folder) ?? folder
        return covers(folder) && covers(target) ? target : nil
    }

    private func covers(_ folder: String) -> Bool {
        let components = Self.components(of: folder)
        return roots.contains { components.starts(with: $0) }
    }

    private static func components(of path: String) -> [String] {
        URL(filePath: resolved(path), directoryHint: .isDirectory).pathComponents
    }

    private static func resolved(_ path: String) -> String {
        guard let real = realpath(path, nil) else { return URL(filePath: path).standardizedFileURL.path }
        defer { free(real) }
        return String(cString: real)
    }

    private static func checkout(containing folder: String) -> String? {
        var current = URL(filePath: folder, directoryHint: .isDirectory)
        while current.path != "/" {
            var isDirectory: ObjCBool = false
            let marker = current.appending(path: ".git", directoryHint: .notDirectory)
            if FileManager.default.fileExists(atPath: marker.path, isDirectory: &isDirectory) {
                return isDirectory.boolValue ? current.path : mainCheckout(of: current, marker: marker) ?? current.path
            }
            current.deleteLastPathComponent()
        }
        return nil
    }

    private static func mainCheckout(of worktree: URL, marker: URL) -> String? {
        guard let pointer = try? String(contentsOf: marker, encoding: .utf8), pointer.hasPrefix(worktreePointer)
        else { return nil }
        let path = pointer.dropFirst(worktreePointer.count).trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = URL(filePath: path, directoryHint: .isDirectory, relativeTo: worktree)
        let common = folder.appending(path: "commondir", directoryHint: .notDirectory)
        guard let shared = try? String(contentsOf: common, encoding: .utf8) else { return nil }
        let repository = URL(filePath: shared.trimmingCharacters(in: .whitespacesAndNewlines),
                             directoryHint: .isDirectory, relativeTo: folder)
        let resolvedRepository = URL(filePath: resolved(repository.path), directoryHint: .isDirectory)
        guard resolvedRepository.lastPathComponent == ".git" else { return nil }
        return resolvedRepository.deletingLastPathComponent().path
    }
}
