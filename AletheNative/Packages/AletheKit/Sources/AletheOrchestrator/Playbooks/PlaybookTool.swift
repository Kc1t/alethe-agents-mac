import AletheIntegrations
import Foundation

enum PlaybookTool {
    static func delegation(
        _ loaded: PlaybooksLoaded, arguments: OrderedJSONObject, context base: PlaybookContext = PlaybookContext()
    ) throws(OrchestratorToolError) -> (arguments: OrderedJSONObject, run: PlaybookPhaseRun) {
        guard let playbook = try PlaybookArguments.name(arguments, "playbook") else {
            throw OrchestratorToolError("playbook must name a playbook from alethe_playbooks")
        }
        if PlaybookShape.present(arguments, "role") != nil {
            throw OrchestratorToolError(
                "pass a playbook phase or a role, not both: the phase decides what a role would")
        }
        let catalog = try loaded.usable()
        guard let phase = try PlaybookArguments.name(arguments, "phase") else {
            let book = try catalog.playbook(playbook)
            throw OrchestratorToolError(
                "phase is required with playbook; the phases of \(playbook): \(book.phaseNames)")
        }
        let context = try PlaybookArguments.context(arguments, base: base)
        let resolution = try PlaybookPhaseResolver.resolve(catalog, playbook: playbook, phase: phase, context: context)
        if resolution.readOnly, arguments["askForApproval"]?.boolValue == true {
            throw OrchestratorToolError("phase \(phase) runs read-only, which cannot be combined with askForApproval")
        }
        return (resolved(arguments, resolution), run(resolution, tasks: arguments["tasks"]?.arrayValue?.count ?? 0))
    }

    private static func resolved(
        _ arguments: OrderedJSONObject, _ resolution: PlaybookPhaseResolution
    ) -> OrderedJSONObject {
        var resolved = arguments
        resolved["agent"] = .string(resolution.agent)
        resolved["model"] = resolution.model.map(OrderedJSON.string)
        resolved["effort"] = resolution.effort.map(OrderedJSON.string)
        resolved["readOnly"] = .bool(resolution.readOnly)
        resolved["isolate"] = .bool(resolution.isolate)
        return resolved
    }

    private static func run(_ resolution: PlaybookPhaseResolution, tasks: Int) -> PlaybookPhaseRun {
        var why = resolution.why
        if let workers = resolution.workers, tasks > Int(workers) {
            why.append("\(tasks) tasks, more than the \(workers) workers the phase plans for")
        }
        why.append(contentsOf: resolution.assumed)
        let tag: OrderedJSONObject = [
            "id": .string(resolution.playbook),
            "name": .optional(resolution.name),
            "phase": .string(resolution.phase),
            "role": .optional(resolution.role),
            "tier": .string(resolution.tier),
            "profile": .string(resolution.profile),
        ]
        var summary = tag
        summary["agent"] = .string(resolution.agent)
        summary["model"] = .optional(resolution.model)
        summary["effort"] = .optional(resolution.effort)
        summary["readOnly"] = .bool(resolution.readOnly)
        summary["isolate"] = .bool(resolution.isolate)
        summary["workers"] = resolution.workers.map { OrderedJSON.integer(Int($0)) } ?? .null
        summary["runner"] = .optional(resolution.runner)
        summary["why"] = .array(why.map(OrderedJSON.string))
        return PlaybookPhaseRun(summary: .object(summary), tag: .object(tag))
    }

    static func listing(_ loaded: PlaybooksLoaded, id: String?) throws(OrchestratorToolError) -> OrderedJSON {
        let catalog = try loaded.usable()
        let settings = catalog.settings
        guard let id else {
            let playbooks = catalog.playbooks.map { entry -> OrderedJSON in
                var listed = summary(entry.id, entry.book, detail: false)
                listed["phases"] = .array(entry.book.phases.map { OrderedJSON.object(phaseSummary($0)) })
                return .object(listed)
            }
            let picks = catalog.pickOrder.map { pick -> OrderedJSON in
                ["when": .string(pick.when), "playbook": .string(pick.playbook)]
            }
            return [
                "profile": .string(catalog.profile), "providers": .array(settings.order.map(OrderedJSON.string)),
                "pickOrder": .array(picks), "playbooks": .array(playbooks), "source": loaded.source,
            ]
        }
        let book = try catalog.playbook(id)
        var entry = summary(id, book, detail: true)
        entry["profile"] = .string(catalog.profile)
        entry["providers"] = .array(settings.order.map(OrderedJSON.string))
        entry["phases"] = .array(book.phases.map { detail(catalog, playbook: id, phase: $0) })
        entry["source"] = loaded.source
        return .object(entry)
    }

    private static func put(_ entry: inout OrderedJSONObject, _ key: String, _ text: String?) {
        if let text = PlaybookShape.some(text) { entry[key] = .string(text) }
    }

    private static func summary(_ id: String, _ book: Playbook, detail: Bool) -> OrderedJSONObject {
        var entry: OrderedJSONObject = ["id": .string(id)]
        put(&entry, "name", book.name)
        put(&entry, "goal", book.goal)
        put(&entry, "pickWhen", book.pickWhen)
        if detail { put(&entry, "saves", book.saves) }
        put(&entry, "avoidWhen", book.avoidWhen)
        if detail { put(&entry, "next", book.next) }
        return entry
    }

    private static func phaseSummary(_ phase: PlaybookPhase) -> OrderedJSONObject {
        var entry: OrderedJSONObject = ["id": .string(phase.id), "who": .string(phase.isLead ? "lead" : "worker")]
        put(&entry, "role", phase.role)
        entry["tier"] = .string(phase.tierName)
        entry["readOnly"] = .bool(phase.readOnly)
        if let workers = phase.workers { entry["workers"] = .unsigned(workers) }
        if let when = phase.when { entry["if"] = when }
        put(&entry, "does", phase.does)
        return entry
    }

    private static func detail(_ catalog: PlaybookCatalog, playbook: String, phase: PlaybookPhase) -> OrderedJSON {
        var entry = phaseSummary(phase)
        let texts = [
            ("provider", phase.provider), ("model", phase.model), ("effort", phase.effort), ("runner", phase.runner),
            ("returns", phase.returns), ("gate", phase.gate), ("with", phase.with), ("after", phase.after),
            ("then", phase.then),
        ]
        for (key, value) in texts { put(&entry, key, value) }
        if let limit = phase.limit { entry["limit"] = limit }
        if phase.isolate { entry["isolate"] = true }
        if !phase.rules.isEmpty { entry["rules"] = .array(phase.rules.map(rule)) }
        if !phase.isLead { entry["resolved"] = resolved(catalog, playbook: playbook, phase: phase) }
        return .object(entry)
    }

    private static func rule(_ rule: PlaybookRule) -> OrderedJSON {
        var choose = OrderedJSONObject()
        for (key, value) in rule.choose.entries { put(&choose, key, value) }
        return ["if": rule.when ?? .null, "use": .object(choose)]
    }

    private static func resolved(_ catalog: PlaybookCatalog, playbook: String, phase: PlaybookPhase) -> OrderedJSON {
        do throws(OrchestratorToolError) {
            let resolution = try PlaybookPhaseResolver.resolve(
                catalog, playbook: playbook, phase: phase.id, context: PlaybookContext())
            return [
                "agent": .string(resolution.agent), "model": .optional(resolution.model),
                "effort": .optional(resolution.effort), "readOnly": .bool(resolution.readOnly),
                "isolate": .bool(resolution.isolate), "why": .array(resolution.why.map(OrderedJSON.string)),
            ]
        } catch {
            return ["error": .string(error.message)]
        }
    }
}
