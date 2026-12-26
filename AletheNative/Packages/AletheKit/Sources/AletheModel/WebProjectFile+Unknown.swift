import AletheFoundation
import Foundation

extension WebProjectFile {
    static func isOpaque(_ terminal: JSONObject, known: Set<String>, beside project: Project) -> Bool {
        let id = terminal["id"]?.stringValue
        let written = project.panes.contains { $0.id.rawValue == id }
        return !written && !known.contains(terminal["kind"]?.stringValue ?? "terminal")
    }

    static func withUnknownFields(_ terminals: JSONValue, of project: Project) -> JSONValue {
        let pairs = project.panes.compactMap { pane -> (String, JSONObject)? in
            if let conversation = pane.content.chatConversationId {
                return (pane.id.rawValue, ["chatConversationId": .string(conversation)])
            }
            if case .worker(let jobId, let plannerId) = pane.content {
                var fields: JSONObject = ["workerJobId": .string(jobId)]
                fields["workerPlannerId"] = plannerId.map(JSONValue.string)
                return (pane.id.rawValue, fields)
            }
            guard case .unknown(_, let content) = pane.content else { return nil }
            return (pane.id.rawValue, content.filter { !["kind", "id", "tabs"].contains($0.key) })
        }
        let fields = Dictionary(pairs) { first, _ in first }
        return .array((terminals.arrayValue ?? []).map { value in
            guard var terminal = value.objectValue,
                  let extra = terminal["id"]?.stringValue.flatMap({ fields[$0] }) else { return value }
            terminal.merge(extra) { _, new in new }
            return .object(terminal)
        })
    }

    static func fallbackName(of pane: Pane) -> String {
        pane.activeTab?.title ?? pane.activeTab?.agent ?? pane.content.kindName
    }
}
