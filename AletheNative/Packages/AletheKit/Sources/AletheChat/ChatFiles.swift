import AletheFoundation
import Foundation

public struct ChatFiles: Sendable {
    public static let index = "chats.json"
    public static let messagesFolder = "chats"
    public static let versionOneBackup = "chats.v1.json"
    public static let attachmentsFolder = "chat-attachments"
    public static let scratchFolder = "chat-scratch"
    static let millisecondsPerSecond: Double = 1_000

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public var indexURL: URL { directory.appending(path: Self.index) }
    public var backupURL: URL { directory.appending(path: Self.versionOneBackup) }
    public var messagesURL: URL { directory.appending(path: Self.messagesFolder, directoryHint: .isDirectory) }
    public var attachmentsURL: URL { directory.appending(path: Self.attachmentsFolder, directoryHint: .isDirectory) }

    public func scratchURL(for id: String) -> URL {
        directory.appending(path: Self.scratchFolder).appending(path: id, directoryHint: .isDirectory)
    }

    public func messagesURL(for id: String) -> URL? {
        guard Self.isFileSafe(id) else { return nil }
        return messagesURL.appending(path: "\(id).json")
    }

    public static func isFileSafe(_ id: String) -> Bool {
        !id.isEmpty && id.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_")
        }
    }

    func readValid(_ url: URL, now: Date) throws -> Data? {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
        guard (try? JSONDecoder().decode(JSONValue.self, from: data)) == nil else { return data }
        let stamp = Int((now.timeIntervalSince1970 * Self.millisecondsPerSecond).rounded(.down))
        let aside = url.deletingLastPathComponent().appending(path: "\(url.lastPathComponent).corrupt-\(stamp)")
        try? FileManager.default.removeItem(at: aside)
        try FileManager.default.moveItem(at: url, to: aside)
        return nil
    }

    func writeAtomically(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
