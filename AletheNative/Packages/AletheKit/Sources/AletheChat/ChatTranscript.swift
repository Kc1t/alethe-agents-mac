import AletheFoundation
import Foundation

public enum ChatTranscript {
    public static let lineLimit = 4_000
    private static let unusedEntryFields = ["toolUseResult"]
    private static let chunkSize = 256 * 1_024

    public static func read(atPath path: String, limit: Int = lineLimit) -> [JSONObject] {
        let kept = Swift.max(limit, 0)
        var entries: [JSONObject] = []
        forEachLine(atPath: path) { line in
            guard let entry = try? JSONDecoder().decode(JSONObject.self, from: line), isKept(entry) else { return }
            entries.append(slim(entry))
            if entries.count >= Swift.max(kept * 2, 1) { entries.removeFirst(entries.count - kept) }
        }
        return Array(entries.suffix(kept))
    }

    static func isKept(_ entry: JSONObject) -> Bool {
        let type = entry["type"]?.stringValue
        return (type == "user" || type == "assistant") && entry["isSidechain"]?.boolValue != true
    }

    static func slim(_ entry: JSONObject) -> JSONObject {
        var slim = entry
        for field in unusedEntryFields { slim[field] = nil }
        guard var message = slim["message"]?.objectValue, let content = message["content"] else { return slim }
        message["content"] = withoutImageData(content)
        slim["message"] = .object(message)
        return slim
    }

    private static func forEachLine(atPath path: String, _ body: (Data) -> Void) {
        guard let handle = FileHandle(forReadingAtPath: path) else { return }
        defer { try? handle.close() }
        var pending = Data()
        while let chunk = try? handle.read(upToCount: chunkSize), !chunk.isEmpty {
            pending.append(chunk)
            var start = pending.startIndex
            while let newline = pending[start...].firstIndex(of: UInt8(ascii: "\n")) {
                let line = pending[start..<newline]
                if !line.isEmpty { body(Data(line)) }
                start = pending.index(after: newline)
            }
            pending = Data(pending[start...])
        }
        if !pending.isEmpty { body(pending) }
    }

    private static func withoutImageData(_ value: JSONValue) -> JSONValue {
        if let items = value.arrayValue { return .array(items.map(withoutImageData)) }
        guard var object = value.objectValue else { return value }
        if object["type"]?.stringValue == "image" {
            object["source"] = nil
        } else if let nested = object["content"] {
            object["content"] = withoutImageData(nested)
        }
        return .object(object)
    }
}
