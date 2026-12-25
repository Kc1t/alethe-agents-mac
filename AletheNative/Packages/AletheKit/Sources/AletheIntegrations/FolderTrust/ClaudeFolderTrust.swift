import Foundation

public struct ClaudeFolderTrust: Sendable {
    private static let lockAttempts = 15
    private static let lockPause: UInt32 = 20_000

    private let config: URL
    private let writer: ConfigFileWriter

    public init(home: McpHome, writer: ConfigFileWriter) {
        config = home.path(".claude.json")
        self.writer = writer
    }

    @discardableResult
    public func accept(_ folder: String) -> Bool {
        guard let before = document() else { return false }
        if Self.isAccepted(folder, in: before.editor) { return true }
        guard takeLock() else { return false }
        defer { rmdir(lock) }
        guard var current = document() else { return false }
        do {
            try current.editor.set(.bool(true), at: Self.path(for: folder))
            try writer.write(current.editor.renderedData(), over: current.snapshot,
                             backupSlot: ConfigBackupSlot(agent: "claude", kind: "trust"))
            return true
        } catch {
            return false
        }
    }

    private var lock: String { config.path + ".lock" }

    private static func path(for folder: String) -> [String] { ["projects", folder, "hasTrustDialogAccepted"] }

    private static func isAccepted(_ folder: String, in editor: JSONConfigEditor) -> Bool {
        editor.value(at: path(for: folder))?.boolValue == true
    }

    private func document() -> (snapshot: ConfigFileSnapshot, editor: JSONConfigEditor)? {
        guard let snapshot = try? writer.read(config), let contents = snapshot.contents,
              let editor = try? JSONConfigEditor(parsing: contents) else { return nil }
        return (snapshot, editor)
    }

    private func takeLock() -> Bool {
        for attempt in 0..<Self.lockAttempts {
            if attempt > 0 { usleep(Self.lockPause) }
            if mkdir(lock, 0o755) == 0 { return true }
            guard errno == EEXIST else { return false }
        }
        return false
    }
}
