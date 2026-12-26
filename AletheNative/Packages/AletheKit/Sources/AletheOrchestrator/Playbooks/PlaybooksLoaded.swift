import AletheIntegrations
import Foundation

public struct PlaybooksLoaded: Sendable {
    var catalog: PlaybookCatalog?
    var loadedAt: UInt64?
    var error: String?

    public init() {}

    init(document: OrderedJSON, nowMs: UInt64) {
        loadedAt = nowMs
        guard document != .null else {
            error = "the playbooks file could not be parsed; fix it in Preferences > Playbooks"
            return
        }
        do throws(OrchestratorToolError) {
            let parsed = try PlaybookCatalog(document: document)
            catalog = parsed
            error = parsed.problemText
        } catch {
            self.error = error.message
        }
    }

    func usable() throws(OrchestratorToolError) -> PlaybookCatalog {
        guard let catalog else {
            let reason = error ?? "the Alethe app has not sent them yet"
            throw OrchestratorToolError("playbooks are still loading or the playbooks file has errors: \(reason)")
        }
        return catalog
    }

    var source: OrderedJSON { ["loadedAt": .optional(loadedAt), "error": .optional(error)] }
}

struct PlaybookPhaseRun: Sendable {
    var summary: OrderedJSON
    var tag: OrderedJSON
}

enum PlaybookArguments {
    static func name(_ arguments: OrderedJSONObject, _ key: String) throws(OrchestratorToolError) -> String? {
        guard let value = PlaybookShape.present(arguments, key) else { return nil }
        guard let text = value.stringValue else {
            throw OrchestratorToolError("\(key) must be a name, got \(value.compactRendered())")
        }
        return PlaybookShape.some(text)
    }

    static func flag(_ arguments: OrderedJSONObject, _ key: String) throws(OrchestratorToolError) -> Bool? {
        guard let value = PlaybookShape.present(arguments, key) else { return nil }
        guard let flag = value.boolValue else {
            throw OrchestratorToolError("\(key) must be true or false, got \(value.compactRendered())")
        }
        return flag
    }

    static func facts(_ arguments: OrderedJSONObject) throws(OrchestratorToolError) -> [String] {
        guard let value = PlaybookShape.present(arguments, "facts") else { return [] }
        let listed: [OrderedJSON]
        if let items = value.arrayValue {
            listed = items
        } else if value.stringValue != nil {
            listed = [value]
        } else {
            throw OrchestratorToolError(
                "facts must be a list of conditions such as checks-failed, got \(value.compactRendered())")
        }
        var facts: [String] = []
        for fact in listed {
            guard let text = fact.stringValue else {
                throw OrchestratorToolError("facts must be condition names, got \(fact.compactRendered())")
            }
            let token = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !token.isEmpty && !facts.contains(token) { facts.append(token) }
        }
        return facts
    }

    static func context(
        _ arguments: OrderedJSONObject, base: PlaybookContext
    ) throws(OrchestratorToolError) -> PlaybookContext {
        var context = base
        context.facts = try facts(arguments)
        context.explicit = try PlaybookExplicit(
            agent: name(arguments, "agent"), model: name(arguments, "model"), effort: name(arguments, "effort"),
            readOnly: flag(arguments, "readOnly"), isolate: flag(arguments, "isolate"))
        return context
    }
}
