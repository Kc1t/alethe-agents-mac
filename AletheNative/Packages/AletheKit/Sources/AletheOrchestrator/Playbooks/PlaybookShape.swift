import AletheIntegrations
import Foundation

struct PlaybookShapeError: Error, Sendable {
    var message: String
}

enum PlaybookShape {
    static func describe(_ value: OrderedJSON) -> String {
        if case .string(let text) = value { return "string " + OrderedJSON.string(text).compactRendered() }
        if case .bool(let flag) = value { return "boolean `\(flag)`" }
        if case .number(let literal) = value {
            let whole = Int64(literal) != nil || UInt64(literal) != nil
            return whole ? "integer `\(literal)`" : "floating point `\(literal)`"
        }
        if case .array = value { return "sequence" }
        if case .object = value { return "map" }
        return "null"
    }

    static func mismatch(_ value: OrderedJSON, _ expected: String) -> PlaybookShapeError {
        PlaybookShapeError(message: "invalid type: \(describe(value)), expected \(expected)")
    }

    static func present(_ object: OrderedJSONObject, _ key: String) -> OrderedJSON? {
        guard let value = object[key], value != .null else { return nil }
        return value
    }

    static func object(_ value: OrderedJSON, _ name: String) throws(PlaybookShapeError) -> OrderedJSONObject {
        guard let object = value.objectValue else { throw mismatch(value, name) }
        return object
    }

    static func text(_ object: OrderedJSONObject, _ key: String) throws(PlaybookShapeError) -> String? {
        guard let value = present(object, key) else { return nil }
        guard let text = value.stringValue else { throw mismatch(value, "a string") }
        return text
    }

    static func required(_ object: OrderedJSONObject, _ key: String) throws(PlaybookShapeError) -> String {
        guard let value = object[key] else { return "" }
        guard let text = value.stringValue else { throw mismatch(value, "a string") }
        return text
    }

    static func flag(_ object: OrderedJSONObject, _ key: String) throws(PlaybookShapeError) -> Bool {
        guard let value = object[key] else { return false }
        guard let flag = value.boolValue else { throw mismatch(value, "a boolean") }
        return flag
    }

    static func count(_ object: OrderedJSONObject, _ key: String) throws(PlaybookShapeError) -> UInt64? {
        guard let value = present(object, key) else { return nil }
        guard let count = value.uint64Value else { throw mismatch(value, "u64") }
        return count
    }

    static func texts(_ object: OrderedJSONObject, _ key: String) throws(PlaybookShapeError) -> [String]? {
        guard let value = present(object, key) else { return nil }
        guard let items = value.arrayValue else { throw mismatch(value, "a sequence") }
        var texts: [String] = []
        for item in items {
            guard let text = item.stringValue else { throw mismatch(item, "a string") }
            texts.append(text)
        }
        return texts
    }

    static func map(_ value: OrderedJSON?) throws(PlaybookShapeError) -> OrderedJSONObject {
        guard let value, value != .null else { return [:] }
        return try object(value, "a map")
    }

    static func list(_ object: OrderedJSONObject, _ key: String) throws(PlaybookShapeError) -> [OrderedJSON] {
        guard let value = present(object, key) else { return [] }
        guard let items = value.arrayValue else { throw mismatch(value, "a sequence") }
        return items
    }

    static func some(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    static func conditions(_ cond: OrderedJSON?) -> [String] {
        guard let cond, cond != .null else { return [] }
        if let token = cond.stringValue { return [token] }
        if let tokens = cond.arrayValue { return tokens.map { $0.stringValue ?? $0.compactRendered() } }
        return [cond.compactRendered()]
    }
}
