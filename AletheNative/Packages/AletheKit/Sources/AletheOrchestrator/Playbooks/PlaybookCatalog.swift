import AletheIntegrations
import Foundation

struct PlaybookCatalog: Sendable {
    var providers: [String] = []
    var known: [String] = []
    var models: [String: [String]] = [:]
    var tiers: PlaybookTierTable = [:]
    var quota: OrderedJSONObject = [:]
    var profile = "base"
    var profiles: [(id: String, profile: PlaybookProfile)] = []
    var pickOrder: [PlaybookPick] = []
    var playbooks: [(id: String, book: Playbook)] = []
    var skipped: [(id: String, error: String)] = []
    var problems: [String] = []

    init(document: OrderedJSON) throws(OrchestratorToolError) {
        guard let root = document.objectValue else {
            throw OrchestratorToolError("the playbooks document is not a mapping")
        }
        guard let books = root["playbooks"]?.objectValue else {
            throw OrchestratorToolError("the playbooks file has no playbooks mapping")
        }
        readProviders(root)
        readModels(root)
        readProfiles(root)
        pickOrder = (root["pickOrder"]?.arrayValue ?? []).compactMap(PlaybookPick.init(json:))
            .filter { !$0.playbook.isEmpty }
        readPlaybooks(books)
        let tiers = section(root, "tiers", PlaybookTierTable()) { try PlaybookTierUse.table($0) }
        let quota = section(root, "quota", OrderedJSONObject()) { try PlaybookShape.map($0) }
        self.tiers = tiers
        self.quota = quota
    }

    private mutating func section<Value>(
        _ root: OrderedJSONObject, _ key: String, _ fallback: Value,
        _ read: (OrderedJSON) throws -> Value
    ) -> Value {
        guard let value = PlaybookShape.present(root, key) else { return fallback }
        do {
            return try read(value)
        } catch {
            let message = (error as? PlaybookShapeError)?.message ?? String(describing: error)
            problems.append("\(key) was ignored: \(message)")
            return fallback
        }
    }

    private mutating func readProviders(_ root: OrderedJSONObject) {
        if let listed = root["providers"]?.arrayValue {
            for id in listed.compactMap(\.stringValue) where !providers.contains(id) { providers.append(id) }
        } else {
            providers = PlaybookProvider.workers
        }
        let adapters = section(root, "adapters", OrderedJSONObject()) { try PlaybookShape.map($0) }
        known = PlaybookProvider.builtIn.map(\.id)
        for id in providers + adapters.keys where !known.contains(id) { known.append(id) }
    }

    private mutating func readModels(_ root: OrderedJSONObject) {
        let listed = section(root, "models", OrderedJSONObject()) { try PlaybookShape.map($0) }
        for id in known {
            var list = PlaybookProvider.named(id)?.models ?? []
            for entry in listed[id]?.arrayValue ?? [] {
                let model = entry.stringValue ?? entry.objectValue?["id"]?.stringValue
                if let model, !list.contains(model) { list.append(model) }
            }
            models[id] = list
        }
    }

    private mutating func readProfiles(_ root: OrderedJSONObject) {
        if let listed = root["profiles"]?.objectValue {
            for entry in listed {
                do throws(PlaybookShapeError) {
                    let parsed = try PlaybookProfile(json: entry.value)
                    profiles.append((entry.key, parsed))
                } catch {
                    problems.append("profile \(entry.key) was ignored: \(error.message)")
                }
            }
        } else {
            profiles.append(("base", PlaybookProfile()))
        }
        let named = root["profile"]?.stringValue.flatMap { id in profiles.contains { $0.id == id } ? id : nil }
        profile = named ?? profiles.first?.id ?? "base"
    }

    private mutating func readPlaybooks(_ books: OrderedJSONObject) {
        for entry in books {
            do throws(PlaybookShapeError) {
                var book = try Playbook(json: entry.value)
                let listed = book.phases.count
                for index in book.phases.indices {
                    book.phases[index].id = book.phases[index].id.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                book.phases.removeAll { $0.id.isEmpty }
                if book.phases.count < listed { problems.append("playbook \(entry.key) has phases without an id") }
                playbooks.append((entry.key, book))
            } catch {
                skipped.append((entry.key, error.message))
            }
        }
    }

    var problemText: String? {
        let all = skipped.map { "playbook \($0.id) was skipped: \($0.error)" } + problems
        return all.isEmpty ? nil : all.joined(separator: "; ")
    }

    func playbook(_ id: String) throws(OrchestratorToolError) -> Playbook {
        if let found = playbooks.first(where: { $0.id == id }) { return found.book }
        if let failed = skipped.first(where: { $0.id == id }) {
            throw OrchestratorToolError("playbook \(id) could not be read: \(failed.error)")
        }
        let ids = playbooks.map(\.id)
        let listed = ids.isEmpty ? "none" : ids.joined(separator: ", ")
        throw OrchestratorToolError("unknown playbook \(id); playbooks: \(listed)")
    }

    func isKnown(_ id: String) -> Bool { known.contains(id) }

    func owner(of model: String) -> String? {
        known.first { models[$0]?.contains(model) == true }
    }

    struct Above {
        let provider: String
        let window: String?
        let limit: Double
    }

    func above(_ token: String) -> Above? {
        guard let marker = token.range(of: "-above:", options: .backwards),
              let limit = Double(token[marker.upperBound...]) else { return nil }
        let head = String(token[..<marker.lowerBound])
        if isKnown(head) { return Above(provider: head, window: nil, limit: limit) }
        let id = known.filter { head.count > $0.count + 1 && head.hasPrefix($0 + "-") }.max { $0.count < $1.count }
        guard let id else { return nil }
        let window = String(head.dropFirst(id.count + 1))
        guard window.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber) }) else { return nil }
        return Above(provider: id, window: window, limit: limit)
    }

    func isProblem(_ cond: OrderedJSON?) -> Bool {
        PlaybookShape.conditions(cond).contains { raw in
            let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let bare = token.hasPrefix("not ")
                ? String(token.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines) : token
            return ["budget-low", "both-low", "all-low"].contains(bare) || bare.hasPrefix("spent-above:")
                || isKnownSuffixed(bare, "-low") || isKnownSuffixed(bare, "-spare") || above(bare) != nil
        }
    }

    func isKnownSuffixed(_ token: String, _ suffix: String) -> Bool {
        token.hasSuffix(suffix) && isKnown(String(token.dropLast(suffix.count)))
    }
}
