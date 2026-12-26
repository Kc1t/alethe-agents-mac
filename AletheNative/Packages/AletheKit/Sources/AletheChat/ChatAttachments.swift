import Foundation

public struct ChatAttachmentError: Error, Hashable, Sendable, CustomStringConvertible {
    public let description: String
}

public enum ChatAttachments {
    public static let maxAttachments = 10
    public static let maxPasteBytes = 25 * 1_024 * 1_024
    private static let kilobyte = 1_024.0
    private static let pastedName = "pasted.png"
    private static let safeSymbols: Set<Character> = [".", "-", "_"]
    private static let mimeTypes = [
        "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif", "webp": "image/webp",
    ]

    public static func imageMime(_ path: String) -> String? {
        mimeTypes[URL(filePath: path).pathExtension.lowercased()]
    }

    public static func info(_ url: URL) -> ChatAttachment? {
        let path = url.path(percentEncoded: false)
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true else { return nil }
        return ChatAttachment(path: path, name: url.lastPathComponent, size: Double(values.fileSize ?? 0),
                              image: imageMime(path) != nil)
    }

    public static func merge(_ current: [ChatAttachment], _ added: [ChatAttachment]) -> [ChatAttachment] {
        let seen = Set(current.map(\.path))
        return Array((current + added.filter { !seen.contains($0.path) }).prefix(maxAttachments))
    }

    public static func save(_ data: Data, named name: String, in files: ChatFiles,
                            at now: Double) throws -> ChatAttachment {
        guard data.count <= maxPasteBytes else {
            throw ChatAttachmentError(description: "attachment_too_large")
        }
        let safe = String(name.map { isSafe($0) ? $0 : "_" })
        let folder = files.attachmentsURL
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(ChatNumber.text(now.rounded()))-\(safe.isEmpty ? pastedName : safe)")
        try data.write(to: url)
        return ChatAttachment(path: url.path(percentEncoded: false), name: url.lastPathComponent,
                              size: Double(data.count), image: imageMime(url.path(percentEncoded: false)) != nil)
    }

    private static func isSafe(_ character: Character) -> Bool {
        (character.isASCII && (character.isLetter || character.isNumber)) || safeSymbols.contains(character)
    }

    public static func formatSize(_ bytes: Double) -> String {
        guard bytes >= kilobyte else { return "\(Int(bytes)) B" }
        guard bytes >= kilobyte * kilobyte else { return "\(Int((bytes / kilobyte).rounded())) KB" }
        return String(format: "%.1f MB", bytes / (kilobyte * kilobyte))
    }
}
