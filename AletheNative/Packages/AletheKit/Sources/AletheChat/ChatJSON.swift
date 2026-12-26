import AletheFoundation
import Foundation

extension JSONValue {
    var finiteNumber: Double? {
        guard case .number(let value) = self, value.isFinite else { return nil }
        return value
    }

    var boolValue: Bool? {
        guard case .bool(let value) = self else { return nil }
        return value
    }

    var nonEmptyString: String? {
        stringValue.flatMap { $0.isEmpty ? nil : $0 }
    }
}

extension Optional where Wrapped == JSONValue {
    var orZero: Double { self?.finiteNumber ?? 0 }

    var isTrue: Bool { self?.boolValue == true }

    var objects: [JSONObject] { self?.arrayValue?.compactMap(\.objectValue) ?? [] }

    var items: [JSONValue] { self?.arrayValue ?? [] }
}

enum ChatNumber {
    static func text(_ value: Double) -> String {
        guard let whole = Int(exactly: value) else { return String(value) }
        return String(whole)
    }

    static func positive(_ value: Double) -> Double? { value > 0 ? value : nil }
}
