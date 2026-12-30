import Foundation

public enum TranscriptImages {
    public static let searchedBytes = 96 * 1024 * 1024
    private static let mark = Data(#""type":"image""#.utf8)
    private static let newline = Data([0x0a])

    public static func transcript(sessionID: String, homeDirectory: String = NSHomeDirectory(),
                                  fileManager: FileManager = .default) -> URL? {
        guard !sessionID.isEmpty, !sessionID.contains("/") else { return nil }
        let projects = "\(homeDirectory)/.claude/projects"
        let folders = (try? fileManager.contentsOfDirectory(atPath: projects)) ?? []
        return folders.lazy.map { "\(projects)/\($0)/\(sessionID).jsonl" }
            .first { fileManager.fileExists(atPath: $0) }.map { URL(filePath: $0) }
    }

    public static func newestFirst(in transcript: URL, searching limit: Int = searchedBytes,
                                   visit: (Data) -> Bool) {
        guard let data = try? Data(contentsOf: transcript, options: .mappedIfSafe) else { return }
        let floor = data.endIndex - min(limit, data.count)
        var end = data.endIndex
        while let found = data.range(of: mark, options: .backwards, in: floor..<end) {
            let start = data.range(of: newline, options: .backwards, in: data.startIndex..<found.lowerBound)?.upperBound
                ?? data.startIndex
            let stop = data.range(of: newline, in: found.upperBound..<data.endIndex)?.lowerBound ?? data.endIndex
            let line = try? JSONSerialization.jsonObject(with: data[start..<stop])
            for image in images(in: line).reversed() where !visit(image) { return }
            guard start > floor else { return }
            end = start
        }
    }

    private static func images(in value: Any?) -> [Data] {
        if let list = value as? [Any] { return list.flatMap { images(in: $0) } }
        guard let object = value as? [String: Any] else { return [] }
        if object["type"] as? String == "image", let source = object["source"] as? [String: Any] {
            return (source["data"] as? String).flatMap { Data(base64Encoded: $0) }.map { [$0] } ?? []
        }
        return object.keys.sorted().flatMap { images(in: object[$0]) }
    }
}
