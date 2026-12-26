import AletheFoundation
import Foundation

enum ChatJSONLine {
    static let newline: UInt8 = 0x0A

    static func render(_ message: JSONObject) -> Data {
        let value = foundation(.object(message))
        let body = try? JSONSerialization.data(withJSONObject: value, options: .withoutEscapingSlashes)
        return (body ?? Data("{}".utf8)) + Data([newline])
    }

    static func event(from line: String) -> JSONObject? {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let value = try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
        return value?.objectValue ?? ["type": .string("raw"), "data": .string(text)]
    }

    static func errorEvent(from line: String) -> JSONObject? {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return ["type": .string("stderr"), "message": .string(text)]
    }

    static func foundation(_ value: JSONValue) -> Any {
        if case .number(let number) = value {
            guard let whole = Int(exactly: number) else { return number }
            return whole
        }
        if case .string(let text) = value { return text }
        if case .bool(let flag) = value { return flag }
        if case .array(let items) = value { return items.map(foundation) }
        if case .object(let fields) = value { return fields.mapValues(foundation) }
        return NSNull()
    }
}
