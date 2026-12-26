import AletheIntegrations
import Foundation

struct PlaybookExplicit: Sendable {
    var agent: String?
    var model: String?
    var effort: String?
    var readOnly: Bool?
    var isolate: Bool?
}

struct PlaybookContext: Sendable {
    var kind: String?
    var effortClass: String?
    var fitness: [String: PlaybookFitness] = [:]
    var facts: [String] = []
    var spentUSD: Double = 0
    var explicit = PlaybookExplicit()
}

struct PlaybookJudge: Sendable {
    let settings: PlaybookSettings
    let context: PlaybookContext
    var assumed: [String] = []

    func fact(_ token: String) -> Bool? {
        if context.facts.contains(token) { return true }
        let denied = context.facts.contains {
            $0.hasPrefix("not ") && $0.dropFirst(4).trimmingCharacters(in: .whitespacesAndNewlines) == token
        }
        return denied ? false : nil
    }

    mutating func assume(_ note: String) {
        if !assumed.contains(note) { assumed.append(note) }
    }

    mutating func holds(_ cond: OrderedJSON?, subject: PlaybookChoice) -> Bool {
        PlaybookShape.conditions(cond).allSatisfy { token($0, subject: subject) }
    }

    mutating func token(_ raw: String, subject: PlaybookChoice) -> Bool {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let negated = token.hasPrefix("not ")
        let bare = negated ? String(token.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines) : token
        if let known = fact(bare) { return known != negated }
        return judge(bare, subject: subject) != negated
    }

    func lowReason(_ provider: String) -> String? {
        if let known = fact("\(provider)-low") { return known ? "\(provider)-low holds" : nil }
        if fact("all-low") == true || fact("both-low") == true { return "all-low holds for \(provider)" }
        guard let snapshot = context.fitness[provider] else { return nil }
        if snapshot.rateLimited { return "\(provider) is rate-limited" }
        guard let load = snapshot.mainLoad(provider), load >= settings.critical else { return nil }
        let limit = Self.whole(settings.critical)
        return "\(provider) is at \(Self.whole(load))% of its quota, past the playbook's \(limit)%"
    }

    static func whole(_ value: Double) -> String { String(format: "%.0f", value) }

    mutating func judge(_ token: String, subject: PlaybookChoice) -> Bool {
        if token == "checks-failed" { return fact("checks-failed-twice") == true }
        if ["narrow", "risky", "budget-low"].contains(token) || PlaybookProvider.outcomes.contains(token) {
            return false
        }
        if let given = classified(token) { return given }
        if token == "all-low" || token == "both-low" {
            let judge = self
            return settings.order.allSatisfy { judge.lowReason($0) != nil }
        }
        if let quota = quotaToken(token) { return quota }
        if let money = moneyToken(token, subject: subject) { return money }
        if let above = aboveToken(token) { return above }
        assume("unknown condition \(token) counts as false")
        return false
    }

    private mutating func classified(_ token: String) -> Bool? {
        if token.hasPrefix("kind:") {
            guard let given = context.kind else {
                assume("no kind was given, so \(token) counts as false")
                return false
            }
            return given == String(token.dropFirst(5))
        }
        guard PlaybookProvider.effortClasses.contains(token) else { return nil }
        guard let given = context.effortClass else {
            assume("no effortClass was given, so \(token) counts as false")
            return false
        }
        return given == token
    }

    private mutating func quotaToken(_ token: String) -> Bool? {
        let catalog = settings.catalog
        if catalog.isKnownSuffixed(token, "-low") {
            let provider = String(token.dropLast(4))
            if lowReason(provider) != nil { return true }
            if context.fitness[provider] == nil {
                assume("there is no quota reading for \(provider), so \(token) counts as false")
            }
            return false
        }
        guard catalog.isKnownSuffixed(token, "-spare") else { return nil }
        assume("spare quota is not read here, so \(token) counts as false unless you pass it in facts")
        return false
    }

    private mutating func moneyToken(_ token: String, subject: PlaybookChoice) -> Bool? {
        if token.hasPrefix("price-above:"), let limit = Double(token.dropFirst(12)) {
            if let model = subject.model, let price = PlaybookPrices.input(subject.provider, model) {
                return price > limit
            }
            let named = subject.model.map { "\(subject.provider) \($0)" } ?? "\(subject.provider)'s default model"
            assume("\(named) has no listed price, so \(token) counts as false")
            return false
        }
        if token.hasPrefix("spent-above:"), let limit = Double(token.dropFirst(12)) {
            return context.spentUSD > limit
        }
        return nil
    }

    private mutating func aboveToken(_ token: String) -> Bool? {
        guard let found = settings.catalog.above(token) else { return nil }
        guard let snapshot = context.fitness[found.provider] else {
            assume("there is no quota reading for \(found.provider), so \(token) counts as false")
            return false
        }
        let used: Double?
        if let window = found.window {
            used = snapshot.windows[window]
        } else {
            used = snapshot.mainLoad(found.provider)
        }
        if let used { return used >= found.limit }
        assume("\(found.provider) reports no \(found.window ?? "main") window, so \(token) counts as false")
        return false
    }
}
