import AletheIntegrations
import Foundation

struct PlaybookTierUse: Sendable, Hashable {
    var model: String?
    var effort: String?

    init(model: String? = nil, effort: String? = nil) {
        self.model = model
        self.effort = effort
    }

    init(json: OrderedJSON) throws(PlaybookShapeError) {
        let object = try PlaybookShape.object(json, "struct TierUse")
        try self.init(model: PlaybookShape.text(object, "model"), effort: PlaybookShape.text(object, "effort"))
    }

    static func table(_ value: OrderedJSON?) throws(PlaybookShapeError) -> [String: [String: PlaybookTierUse]] {
        var table: [String: [String: PlaybookTierUse]] = [:]
        for row in try PlaybookShape.map(value) {
            var parsed: [String: PlaybookTierUse] = [:]
            for entry in try PlaybookShape.object(row.value, "a map") {
                parsed[entry.key] = try PlaybookTierUse(json: entry.value)
            }
            table[row.key] = parsed
        }
        return table
    }
}

typealias PlaybookTierTable = [String: [String: PlaybookTierUse]]

struct PlaybookProfile: Sendable {
    var order: [String]?
    var quota: OrderedJSONObject = [:]
    var tiers: PlaybookTierTable = [:]

    init() {}

    init(json: OrderedJSON) throws(PlaybookShapeError) {
        let object = try PlaybookShape.object(json, "struct Profile")
        order = try PlaybookShape.texts(object, "order")
        quota = try PlaybookShape.map(object["quota"])
        tiers = try PlaybookTierUse.table(object["tiers"])
    }
}

struct PlaybookPick: Sendable {
    var when: String
    var playbook: String

    init?(json: OrderedJSON) {
        guard let object = json.objectValue,
              let when = try? PlaybookShape.required(object, "when"),
              let playbook = try? PlaybookShape.required(object, "playbook") else { return nil }
        self.when = when
        self.playbook = playbook
    }
}

struct PlaybookPhaseUse: Sendable {
    var tier: String?
    var provider: String?
    var model: String?
    var effort: String?

    init() {}

    init(json: OrderedJSON?) throws(PlaybookShapeError) {
        guard let json else { return }
        let object = try PlaybookShape.object(json, "struct PhaseUse")
        tier = try PlaybookShape.text(object, "tier")
        provider = try PlaybookShape.text(object, "provider")
        model = try PlaybookShape.text(object, "model")
        effort = try PlaybookShape.text(object, "effort")
    }

    var entries: [(String, String?)] { [("tier", tier), ("provider", provider), ("model", model), ("effort", effort)] }
}

struct PlaybookRule: Sendable {
    var when: OrderedJSON?
    var choose: PlaybookPhaseUse

    init(json: OrderedJSON) throws(PlaybookShapeError) {
        let object = try PlaybookShape.object(json, "struct Rule")
        when = PlaybookShape.present(object, "if")
        choose = try PlaybookPhaseUse(json: object["use"])
    }
}

struct PlaybookPhase: Sendable {
    var id: String
    var role, who, tier, provider, model, effort: String?
    var readOnly: Bool
    var workers: UInt64?
    var isolate: Bool
    var runner, with, after: String?
    var when: OrderedJSON?
    var then, does, returns: String?
    var limit: OrderedJSON?
    var gate: String?
    var rules: [PlaybookRule] = []

    init(json: OrderedJSON) throws(PlaybookShapeError) {
        let object = try PlaybookShape.object(json, "struct Phase")
        func text(_ key: String) throws(PlaybookShapeError) -> String? { try PlaybookShape.text(object, key) }
        id = try PlaybookShape.required(object, "id")
        role = try text("role"); who = try text("who"); tier = try text("tier")
        provider = try text("provider"); model = try text("model"); effort = try text("effort")
        readOnly = try PlaybookShape.flag(object, "readOnly")
        workers = try PlaybookShape.count(object, "workers")
        isolate = try PlaybookShape.flag(object, "isolate")
        runner = try text("runner"); with = try text("with"); after = try text("after")
        when = PlaybookShape.present(object, "if")
        then = try text("then"); does = try text("does"); returns = try text("returns")
        limit = PlaybookShape.present(object, "limit")
        gate = try text("gate")
        for rule in try PlaybookShape.list(object, "rules") { try rules.append(PlaybookRule(json: rule)) }
    }

    var isLead: Bool { PlaybookShape.some(who) == "lead" }
    var tierName: String { PlaybookShape.some(tier) ?? "standard" }
}

struct Playbook: Sendable {
    var name, goal, pickWhen, saves, avoidWhen, next: String?
    var phases: [PlaybookPhase] = []

    init(json: OrderedJSON) throws(PlaybookShapeError) {
        let object = try PlaybookShape.object(json, "struct Playbook")
        func text(_ key: String) throws(PlaybookShapeError) -> String? { try PlaybookShape.text(object, key) }
        name = try text("name"); goal = try text("goal"); pickWhen = try text("pickWhen")
        saves = try text("saves"); avoidWhen = try text("avoidWhen"); next = try text("next")
        for phase in try PlaybookShape.list(object, "phases") { try phases.append(PlaybookPhase(json: phase)) }
    }

    var phaseNames: String {
        phases.map { $0.isLead ? "\($0.id) (lead)" : $0.id }.joined(separator: ", ")
    }
}

struct PlaybookProvider: Sendable {
    let id: String
    let effort: Bool
    let main: [String]
    let models: [String]

    static let builtIn: [PlaybookProvider] = [
        .init(id: "claude", effort: true, main: ["5h", "week"], models: ["haiku", "sonnet", "opus"]),
        .init(id: "codex", effort: true, main: ["5h", "week"], models: []),
        .init(id: "agy", effort: true, main: ["gemini", "claude"], models: []),
        .init(id: "kimi", effort: false, main: ["5h", "week"], models: []),
        .init(id: "kiro", effort: true, main: ["credits"], models: []),
        .init(id: "copilot", effort: false, main: ["premium"], models: []),
        .init(id: "gemini", effort: false, main: ["day"], models: []),
    ]

    static func named(_ id: String) -> PlaybookProvider? { builtIn.first { $0.id == id } }

    static let tiers = ["cheap", "standard", "strong"]
    static let workers = ["claude", "codex"]
    static let effortClasses = ["light", "standard", "deep"]
    static let outcomes = [
        "checks-failed", "checks-failed-twice", "report-weak", "conflict", "stuck", "no-pass", "findings-left",
    ]
    static let customMain = ["credits"]
}
