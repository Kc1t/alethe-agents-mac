import AletheIntegrations
import Foundation

struct PlaybookChoice: Sendable, Equatable {
    var provider: String
    var tier: String
    var model: String?
    var effort: String?
}

struct PlaybookSettings: Sendable {
    let catalog: PlaybookCatalog
    let order: [String]
    let tiers: PlaybookTierTable
    let critical: Double
    let whenLow: String
    let whenSpare: String
    let onBothCritical: String

    static func unsupported(_ provider: String) -> String {
        PlaybookProvider.workers.contains(provider)
            ? "a Claude worker cannot be held to read-only here" : "only claude and codex run as Alethe workers"
    }

    func supports(_ provider: String, readOnly: Bool) -> Bool {
        PlaybookProvider.workers.contains(provider) && !(readOnly && provider == "claude")
    }

    func pin(of phase: PlaybookPhase) -> String? {
        guard let id = PlaybookShape.some(phase.provider), id != "auto", catalog.providers.contains(id) else {
            return nil
        }
        return id
    }

    func nextProvider(from: String, readOnly: Bool, low: [String] = []) -> String? {
        let count = order.count
        guard count > 0 else { return nil }
        let start = order.firstIndex(of: from) ?? count - 1
        return (1...count).map { order[(start + $0) % count] }
            .first { $0 != from && supports($0, readOnly: readOnly) && !low.contains($0) }
    }

    func noWorker(_ phaseID: String, readOnly: Bool) -> String {
        let listed = order.isEmpty ? "none" : order.joined(separator: ", ")
        if readOnly && order.contains("claude") {
            return "phase \(phaseID) runs read-only, which only a codex worker can be held to here, "
                + "and codex is not among the playbook's providers (\(listed))"
        }
        return "none of the playbook's providers (\(listed)) runs as an Alethe worker; Alethe runs claude and codex"
    }

    func base(_ phase: PlaybookPhase, readOnly: Bool, fallback: String?, why: inout [String]) -> PlaybookChoice {
        let provider = baseProvider(phase, readOnly: readOnly, fallback: fallback ?? "codex", why: &why)
        let tier = phase.tierName
        let model = PlaybookShape.some(phase.model)
        let keep = model.map { owned in catalog.owner(of: owned).map { $0 == provider } ?? true } ?? false
        if let model, !keep {
            why.append("the phase's model \(model) belongs to another provider, so \(provider) runs its own "
                + "\(tier) model")
        }
        return PlaybookChoice(provider: provider, tier: tier, model: keep ? model : nil,
                              effort: PlaybookShape.some(phase.effort))
    }

    private func baseProvider(
        _ phase: PlaybookPhase, readOnly: Bool, fallback: String, why: inout [String]
    ) -> String {
        if let pinned = pin(of: phase) {
            if supports(pinned, readOnly: readOnly) { return pinned }
            guard let next = nextProvider(from: pinned, readOnly: readOnly) else { return fallback }
            why.append("\(next) runs it: the phase pins \(pinned), but \(Self.unsupported(pinned))")
            return next
        }
        guard let index = order.firstIndex(where: { supports($0, readOnly: readOnly) }) else { return fallback }
        let skipped = Array(order[..<index])
        if !skipped.isEmpty {
            var reasons: [String] = []
            for id in skipped where !reasons.contains(Self.unsupported(id)) { reasons.append(Self.unsupported(id)) }
            let verb = skipped.count == 1 ? "comes" : "come"
            why.append("\(order[index]) runs it: \(skipped.joined(separator: " and ")) \(verb) first in the order, "
                + "but \(reasons.joined(separator: ", and "))")
        }
        return order[index]
    }

    func ruleFits(_ rule: PlaybookRule, provider: String) -> Bool {
        guard let model = PlaybookShape.some(rule.choose.model) else { return true }
        if PlaybookShape.some(rule.choose.provider) != nil { return true }
        return catalog.owner(of: model).map { $0 == provider } ?? true
    }

    func finalize(_ choice: PlaybookChoice) -> (model: String?, effort: String?) {
        let defaults = tiers[choice.tier]?[choice.provider]
        let model = choice.model ?? PlaybookShape.some(defaults?.model)
        guard PlaybookProvider.named(choice.provider)?.effort == true else { return (model, nil) }
        return (model, choice.effort ?? PlaybookShape.some(defaults?.effort))
    }

    static func apply(_ choose: PlaybookPhaseUse, to base: PlaybookChoice) -> PlaybookChoice {
        var next = base
        if let tier = PlaybookShape.some(choose.tier) {
            next.tier = tier
            next.model = nil
            next.effort = nil
        }
        if let provider = PlaybookShape.some(choose.provider), provider != next.provider {
            next.provider = provider
            next.model = nil
        }
        if let model = PlaybookShape.some(choose.model) { next.model = model }
        if let effort = PlaybookShape.some(choose.effort) { next.effort = effort }
        return next
    }
}

extension PlaybookCatalog {
    var settings: PlaybookSettings {
        let active = profiles.first { $0.id == profile }?.profile
        var order: [String] = []
        for id in (active?.order ?? []) + providers where providers.contains(id) && !order.contains(id) {
            order.append(id)
        }
        var quota = self.quota
        for entry in active?.quota ?? [:] { quota[entry.key] = entry.value }
        func text(_ key: String, _ fallback: String) -> String {
            quota[key]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? fallback
        }
        return PlaybookSettings(
            catalog: self, order: order, tiers: mergedTiers(active),
            critical: quota["criticalThreshold"]?.doubleValue ?? 80,
            whenLow: text("whenLow", "switch-provider"), whenSpare: text("whenSpare", "spend-strong"),
            onBothCritical: text("onBothCritical", "ask")
        )
    }

    private func mergedTiers(_ active: PlaybookProfile?) -> PlaybookTierTable {
        var merged = PlaybookTierTable()
        for tier in PlaybookProvider.tiers {
            var row: [String: PlaybookTierUse] = [:]
            for provider in providers {
                let base = tiers[tier]?[provider]
                let over = active?.tiers[tier]?[provider]
                guard base != nil || over != nil else { continue }
                row[provider] = PlaybookTierUse(
                    model: PlaybookShape.some(over?.model) ?? PlaybookShape.some(base?.model),
                    effort: PlaybookShape.some(over?.effort) ?? PlaybookShape.some(base?.effort))
            }
            merged[tier] = row
        }
        return merged
    }
}

struct PlaybookFitness: Sendable, Hashable {
    var used: Double?
    var windows: [String: Double]
    var rateLimited: Bool

    init(used: Double?, windows: [String: Double] = [:], rateLimited: Bool = false) {
        self.used = used
        self.windows = windows
        self.rateLimited = rateLimited
    }

    init(_ fitness: AgentFitness) {
        self.init(used: Double(fitness.used), windows: fitness.windows.mapValues { Double($0) },
                  rateLimited: fitness.rateLimited)
    }

    func mainLoad(_ provider: String) -> Double? {
        if rateLimited { return 100 }
        let names = PlaybookProvider.named(provider)?.main ?? PlaybookProvider.customMain
        return names.compactMap { windows[$0] }.max() ?? used
    }
}

enum PlaybookPrices {
    static let table: [String: Double] = {
        guard let url = OrchestratorMCP.resourceBundle.url(forResource: "prices", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let models = (try? OrderedJSON.parse(data))?.objectValue?["models"]?.objectValue else { return [:] }
        var table: [String: Double] = [:]
        for entry in models where entry.value.objectValue?["output"]?.doubleValue != nil {
            if let input = entry.value.objectValue?["input"]?.doubleValue { table[entry.key] = input }
        }
        return table
    }()

    static func input(_ provider: String, _ model: String) -> Double? { table["\(provider)/\(model)"] }
}
