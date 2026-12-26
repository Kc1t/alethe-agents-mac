import AletheIntegrations
import Foundation

struct PlaybookPhaseResolution: Sendable {
    var playbook: String
    var name: String?
    var phase: String
    var profile: String
    var agent: String
    var model: String?
    var effort: String?
    var readOnly: Bool
    var isolate: Bool
    var workers: UInt8?
    var runner: String?
    var tier: String
    var role: String?
    var why: [String]
    var assumed: [String]
}

struct PlaybookPhaseResolver {
    let catalog: PlaybookCatalog
    let settings: PlaybookSettings
    let book: Playbook
    let phase: PlaybookPhase
    let context: PlaybookContext
    let readOnly: Bool
    let base: PlaybookChoice
    var judge: PlaybookJudge
    var why: [String]
    var picked: PlaybookChoice
    var chosen: (index: Int, rule: PlaybookRule)?
    var low: [String] = []
    var stuck = false

    static func resolve(
        _ catalog: PlaybookCatalog, playbook: String, phase: String, context: PlaybookContext
    ) throws(OrchestratorToolError) -> PlaybookPhaseResolution {
        var resolver = try PlaybookPhaseResolver(catalog, playbook: playbook, phase: phase, context: context)
        resolver.applyRules()
        resolver.applyQuota()
        resolver.applySpare()
        return try resolver.finish(playbook)
    }

    private init(
        _ catalog: PlaybookCatalog, playbook: String, phase phaseID: String, context: PlaybookContext
    ) throws(OrchestratorToolError) {
        let book = try catalog.playbook(playbook)
        guard let phase = book.phases.first(where: { $0.id == phaseID }) else {
            throw OrchestratorToolError("playbook \(playbook) has no phase \(phaseID); its phases: \(book.phaseNames)")
        }
        if phase.isLead { throw OrchestratorToolError("phase \(phaseID) is the lead's own step: do it yourself") }
        let settings = catalog.settings
        var why: [String] = []
        var readOnly = phase.readOnly
        if let wanted = context.explicit.readOnly, wanted != readOnly {
            why.append("readOnly \(wanted) overrides the phase's readOnly \(readOnly)")
            readOnly = wanted
        }
        let agent = PlaybookShape.some(context.explicit.agent)
        if agent == nil, !settings.order.contains(where: { settings.supports($0, readOnly: readOnly) }) {
            throw OrchestratorToolError(settings.noWorker(phaseID, readOnly: readOnly))
        }
        let base = settings.base(phase, readOnly: readOnly, fallback: agent, why: &why)
        self.catalog = catalog
        self.settings = settings
        self.book = book
        self.phase = phase
        self.context = context
        self.readOnly = readOnly
        self.base = base
        self.judge = PlaybookJudge(settings: settings, context: context)
        self.why = why
        self.picked = base
    }

    private mutating func applyRules() {
        let defaults = settings.finalize(base)
        let subject = PlaybookChoice(provider: base.provider, tier: base.tier, model: defaults.model,
                                     effort: defaults.effort)
        for (index, rule) in phase.rules.enumerated() {
            guard settings.ruleFits(rule, provider: base.provider), judge.holds(rule.when, subject: subject) else {
                continue
            }
            picked = PlaybookSettings.apply(rule.choose, to: base)
            why.append("rule \(index + 1) (\(Self.conditionText(rule.when))) applies: \(Self.useText(rule.choose))")
            chosen = (index, rule)
            break
        }
        guard chosen != nil, !settings.supports(picked.provider, readOnly: readOnly),
              let next = settings.nextProvider(from: picked.provider, readOnly: readOnly) else { return }
        why.append("\(next) runs it: the rule asks for \(picked.provider), but "
            + PlaybookSettings.unsupported(picked.provider))
        picked.provider = next
        picked.model = nil
    }

    private mutating func applyQuota() {
        let judge = self.judge
        low = settings.order.filter { judge.lowReason($0) != nil }
        guard let reason = judge.lowReason(picked.provider) else { return }
        stuck = true
        if let chosen, PlaybookShape.some(chosen.rule.choose.provider) != nil {
            why.append("\(reason), but rule \(chosen.index + 1) pins \(picked.provider)")
        } else if settings.whenLow != "switch-provider" {
            why.append("\(reason); quota.whenLow is \(settings.whenLow), so it stays there")
        } else if let next = settings.nextProvider(from: picked.provider, readOnly: readOnly, low: low) {
            why.append("\(reason), so \(next) runs it")
            picked.provider = next
            picked.model = nil
            stuck = false
        } else {
            why.append("\(reason), and no other provider can run this phase; quota.onBothCritical is "
                + settings.onBothCritical)
        }
    }

    private mutating func applySpare() {
        let judge = self.judge
        let picked = self.picked
        let low = self.low
        let readOnly = self.readOnly
        let settings = self.settings
        let pinned = chosen.flatMap { PlaybookShape.some($0.rule.choose.provider) } ?? settings.pin(of: phase)
        let spareTo = settings.order.first { id in
            judge.fact("\(id)-spare") == true && !low.contains(id) && settings.supports(id, readOnly: readOnly)
                && (pinned == nil || picked.provider == id)
        }
        let problem = chosen.map { catalog.isProblem($0.rule.when) } ?? false
        let spend = !stuck && settings.whenSpare != "ignore" && judge.fact("budget-low") != true && !problem
        guard let spareTo, spend else { return }
        let strong = settings.whenSpare == "spend-strong"
        let next = strong
            ? PlaybookChoice(provider: spareTo, tier: "strong", model: nil, effort: nil)
            : PlaybookChoice(provider: spareTo, tier: picked.tier,
                             model: picked.provider == spareTo ? picked.model : nil, effort: picked.effort)
        guard next.provider != picked.provider || next.tier != picked.tier else { return }
        why.append(strong ? "\(spareTo)-spare holds, so its spare quota runs the strong tier"
                          : "\(spareTo)-spare holds, so \(spareTo) runs it")
        self.picked = next
    }

    private func finish(_ playbook: String) throws(OrchestratorToolError) -> PlaybookPhaseResolution {
        var picked = self.picked
        var why = self.why
        let explicit = context.explicit
        if let agent = PlaybookShape.some(explicit.agent), agent != picked.provider {
            why.append("agent \(agent) overrides the phase's \(picked.provider)")
            picked.provider = agent
            picked.model = nil
        }
        if readOnly && picked.provider == "claude" {
            throw OrchestratorToolError("phase \(phase.id) runs read-only, and a Claude worker cannot be held to "
                + "read-only here: leave agent out to run it on codex, or pass readOnly false")
        }
        let (model, effort) = settings.finalize(picked)
        let chosenModel = Self.override(model, with: explicit.model, label: "model", why: &why)
        let chosenEffort = Self.override(effort, with: explicit.effort, label: "effort", why: &why)
        var isolate = phase.isolate
        if let wanted = explicit.isolate, wanted != isolate {
            why.append("isolate \(wanted) overrides the phase's isolate \(isolate)")
            isolate = wanted
        }
        return PlaybookPhaseResolution(
            playbook: playbook, name: PlaybookShape.some(book.name), phase: phase.id, profile: catalog.profile,
            agent: picked.provider, model: chosenModel, effort: chosenEffort, readOnly: readOnly, isolate: isolate,
            workers: phase.workers.map { UInt8(min(max($0, 1), 16)) }, runner: PlaybookShape.some(phase.runner),
            tier: picked.tier, role: PlaybookShape.some(phase.role), why: why, assumed: judge.assumed
        )
    }

    private static func override(
        _ value: String?, with wanted: String?, label: String, why: inout [String]
    ) -> String? {
        guard let wanted = PlaybookShape.some(wanted) else { return value }
        if value != wanted { why.append("\(label) \(wanted) overrides \(value ?? "the CLI's default")") }
        return wanted
    }

    static func conditionText(_ cond: OrderedJSON?) -> String {
        PlaybookShape.conditions(cond).joined(separator: " and ")
    }

    static func useText(_ choose: PlaybookPhaseUse) -> String {
        choose.entries.compactMap { label, value in PlaybookShape.some(value).map { "\(label) \($0)" } }
            .joined(separator: ", ")
    }
}
