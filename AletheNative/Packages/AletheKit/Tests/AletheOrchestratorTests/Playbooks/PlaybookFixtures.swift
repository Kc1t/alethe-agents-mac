import AletheIntegrations
@testable import AletheOrchestrator
import Foundation

enum PlaybookFixtures {
    static let buildRules: OrderedJSON = [
        ["if": ["deep", "claude-opus-above:50"], "use": ["model": "sonnet", "effort": "high"]],
        ["if": "deep", "use": ["tier": "strong"]],
        ["if": "kind:docs", "use": ["tier": "cheap"]],
        ["if": "checks-failed", "use": ["provider": "codex", "effort": "xhigh"]],
        ["if": "price-above:3", "use": ["tier": "cheap"]],
    ]

    static let scout: OrderedJSON = [
        "name": "Scout, then build",
        "goal": "Map the code cheaply, then write the change.",
        "phases": [
            ["id": "brief", "role": "planner", "who": "lead", "tier": "strong", "readOnly": true],
            ["id": "read", "role": "scout", "tier": "cheap", "readOnly": true, "workers": 2,
             "gate": "The scout reports agree."],
            ["id": "build", "role": "builder", "tier": "standard", "rules": buildRules],
            ["id": "review", "role": "reviewer", "tier": "standard", "provider": "claude", "readOnly": true],
        ],
    ]

    static let tiers: OrderedJSON = [
        "cheap": ["claude": ["model": "haiku", "effort": "low"], "codex": ["effort": "low"]],
        "standard": [
            "claude": ["model": "sonnet", "effort": "medium"],
            "codex": ["model": "gpt-5.5", "effort": "medium"],
        ],
        "strong": ["claude": ["model": "opus", "effort": "high"], "codex": ["effort": "high"]],
    ]

    static let savings: OrderedJSON = [
        "order": ["codex"],
        "quota": ["criticalThreshold": 60],
        "tiers": ["standard": ["claude": ["effort": "high"]]],
    ]

    static let document: OrderedJSON = [
        "providers": ["claude", "codex"],
        "tiers": tiers,
        "quota": ["criticalThreshold": 80],
        "profile": "base",
        "profiles": ["base": ["name": "Base"], "savings": savings],
        "pickOrder": [["when": "Unfamiliar code", "playbook": "scout"]],
        "playbooks": ["scout": scout],
    ]

    static func catalog(_ document: OrderedJSON = document) throws -> PlaybookCatalog {
        try PlaybookCatalog(document: document)
    }

    static func resolve(
        _ catalog: PlaybookCatalog, _ phase: String, _ context: PlaybookContext = PlaybookContext()
    ) throws -> PlaybookPhaseResolution {
        try PlaybookPhaseResolver.resolve(catalog, playbook: "scout", phase: phase, context: context)
    }

    static func refusal(
        _ catalog: PlaybookCatalog, _ playbook: String, _ phase: String, _ context: PlaybookContext = PlaybookContext()
    ) -> String? {
        do throws(OrchestratorToolError) {
            _ = try PlaybookPhaseResolver.resolve(catalog, playbook: playbook, phase: phase, context: context)
            return nil
        } catch {
            return error.message
        }
    }

    static func fitness(_ agent: String, _ windows: [String: Double]) -> [String: PlaybookFitness] {
        [agent: PlaybookFitness(used: 0, windows: windows)]
    }

    static func setting(_ value: OrderedJSON, _ path: [String], to replacement: OrderedJSON) -> OrderedJSON {
        guard let key = path.first else { return replacement }
        let rest = Array(path.dropFirst())
        if var items = value.arrayValue, let index = Int(key), items.indices.contains(index) {
            items[index] = setting(items[index], rest, to: replacement)
            return .array(items)
        }
        var object = value.objectValue ?? [:]
        object[key] = setting(object[key] ?? [:], rest, to: replacement)
        return .object(object)
    }

    static func edited(_ path: String, _ replacement: OrderedJSON, in value: OrderedJSON = document) -> OrderedJSON {
        setting(value, path.split(separator: ".").map(String.init), to: replacement)
    }
}
