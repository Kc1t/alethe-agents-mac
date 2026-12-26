import Foundation

public struct PlaybooksFileError: Error, Equatable, Sendable, CustomStringConvertible {
    public let message: String

    public var description: String { message }
}

public struct PlaybooksFile: Sendable, Hashable {
    public struct Contents: Sendable, Equatable {
        public var text: String
        public var path: String
        public var custom: Bool
    }

    public static let fileName = "alethe-playbooks.yaml"
    public static let maxBytes = 1 << 20
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static func standard(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> PlaybooksFile {
        func setting(_ key: String) -> String? { environment[key].flatMap { $0.isEmpty ? nil : $0 } }
        if let configured = setting("ALETHE_ORCHESTRATE_PLAYBOOKS") {
            return PlaybooksFile(url: URL(filePath: configured))
        }
        let policy = setting("ALETHE_ORCHESTRATE_POLICY").map { URL(filePath: $0) }
            ?? (setting("XDG_CONFIG_HOME").map { URL(filePath: $0) } ?? home.appending(path: ".config"))
                .appending(path: "alethe").appending(path: "orchestrate.json")
        return PlaybooksFile(url: policy.deletingLastPathComponent().appending(path: fileName))
    }

    public static let bundled: String = {
        guard let url = OrchestratorMCP.resourceBundle.url(forResource: "playbooks", withExtension: "yaml"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else {
            assertionFailure("playbooks.yaml is missing or unreadable")
            return ""
        }
        return text
    }()

    public var backup: URL { url.deletingPathExtension().appendingPathExtension("yaml.bak") }

    public func read() throws(PlaybooksFileError) -> Contents {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return Contents(text: Self.bundled, path: url.path, custom: false)
        }
        do {
            return Contents(text: try String(contentsOf: url, encoding: .utf8), path: url.path, custom: true)
        } catch {
            throw PlaybooksFileError(message: "read_failed:\(error.localizedDescription)")
        }
    }

    @discardableResult
    public func write(_ text: String) throws(PlaybooksFileError) -> Contents {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.utf8.count <= Self.maxBytes else {
            throw PlaybooksFileError(message: "invalid_playbooks")
        }
        let staging = url.deletingPathExtension().appendingPathExtension("yaml.tmp")
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
        } catch {
            throw PlaybooksFileError(message: "mkdir_failed:\(error.localizedDescription)")
        }
        do {
            try Data(text.utf8).write(to: staging)
        } catch {
            throw PlaybooksFileError(message: "write_failed:\(error.localizedDescription)")
        }
        guard rename(staging.path, url.path) == 0 else {
            let reason = String(cString: strerror(errno))
            try? FileManager.default.removeItem(at: staging)
            throw PlaybooksFileError(message: "write_failed:\(reason)")
        }
        return try read()
    }

    @discardableResult
    public func reset() throws(PlaybooksFileError) -> Contents {
        if FileManager.default.fileExists(atPath: url.path), rename(url.path, backup.path) != 0 {
            throw PlaybooksFileError(message: "backup_failed:\(String(cString: strerror(errno)))")
        }
        return try write(Self.bundled)
    }
}
