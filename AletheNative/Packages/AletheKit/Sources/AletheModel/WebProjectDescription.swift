import AletheFoundation
import Foundation

struct WebProjectDescription {
    var text: String?
    var writtenAt: Date?

    init(text: String?, writtenAt: Date?) {
        self.text = text
        self.writtenAt = writtenAt
    }

    init(web raw: JSONObject) {
        self.init(raw["description"]?.stringValue, milliseconds: raw["describedAt"]?.intValue.map(Double.init))
    }

    init(imported raw: [String: Any]) {
        self.init(raw["description"] as? String, milliseconds: raw["describedAt"] as? Double)
    }

    private init(_ text: String?, milliseconds: Double?) {
        guard let text, !text.isEmpty else { return }
        self.text = text
        writtenAt = milliseconds.map { Date(timeIntervalSince1970: $0 / 1_000) }
    }

    func write(to raw: inout JSONObject) {
        raw["description"] = text.map(JSONValue.string)
        raw["describedAt"] = writtenAt.map { .number(($0.timeIntervalSince1970 * 1_000).rounded()) }
    }
}

extension WebProjectFile {
    static func describedGrids(_ grids: [ProjectGrid], encoded: JSONValue?) -> [JSONValue] {
        zip(grids, encoded?.arrayValue ?? []).map { grid, value in
            guard var raw = value.objectValue else { return value }
            WebProjectDescription(text: grid.description, writtenAt: grid.describedAt).write(to: &raw)
            return .object(raw)
        }
    }
}
