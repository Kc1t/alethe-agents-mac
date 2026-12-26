import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private typealias Fixtures = PlaybookFixtures

@Suite struct PlaybookResolutionTests {
    @Test func theActiveProfileMergesLikeTheSkill() throws {
        let catalog = try Fixtures.catalog(Fixtures.edited("profile", "savings"))
        let settings = catalog.settings
        #expect(settings.order == ["codex", "claude"])
        #expect(settings.critical == 60)
        #expect(settings.tiers["standard"]?["claude"] == PlaybookTierUse(model: "sonnet", effort: "high"))

        let build = try Fixtures.resolve(catalog, "build")
        #expect(build.agent == "codex")
        #expect(build.profile == "savings")
        #expect(build.tier == "cheap", "codex/gpt-5.5 lists $5 input, past price-above:3: \(build.why)")
        #expect(build.effort == "low")
    }

    @Test func aTierResolvesOnTheProviderThatRunsIt() throws {
        let catalog = try Fixtures.catalog()
        let build = try Fixtures.resolve(catalog, "build")
        #expect(build.agent == "claude")
        #expect(build.model == "sonnet")
        #expect(build.effort == "medium")
        #expect(build.tier == "standard")

        let moved = try Fixtures.resolve(catalog, "build", PlaybookContext(explicit: PlaybookExplicit(agent: "codex")))
        #expect(moved.agent == "codex")
        #expect(moved.model == "gpt-5.5")
        #expect(moved.why.contains { $0.contains("agent codex overrides") }, "\(moved.why)")
    }

    @Test func rulesFollowKindEffortAndQuota() throws {
        let catalog = try Fixtures.catalog()
        let deep = { (fitness: [String: PlaybookFitness]) in
            PlaybookContext(kind: "code", effortClass: "deep", fitness: fitness)
        }
        let strong = try Fixtures.resolve(catalog, "build", deep([:]))
        #expect(strong.tier == "strong")
        #expect(strong.model == "opus")
        #expect(strong.assumed.contains { $0.contains("no quota reading for claude") }, "\(strong.assumed)")

        let saving = try Fixtures.resolve(catalog, "build",
                                          deep(Fixtures.fitness("claude", ["5h": 10, "week": 20, "opus": 70])))
        #expect(saving.model == "sonnet")
        #expect(saving.effort == "high")

        let docs = try Fixtures.resolve(catalog, "build", PlaybookContext(kind: "docs"))
        #expect(docs.model == "haiku")

        let busy = Fixtures.fitness("claude", ["5h": 91, "week": 40])
        let low = try Fixtures.resolve(catalog, "build", PlaybookContext(kind: "code", fitness: busy))
        #expect(low.agent == "codex")
        #expect(low.model == "gpt-5.5")
        #expect(low.why.contains { $0.contains("claude is at 91%") }, "\(low.why)")
    }

    @Test func factsTheLeadPassesDecideTheirRules() throws {
        let catalog = try Fixtures.catalog()
        let failed = try Fixtures.resolve(catalog, "build", PlaybookContext(facts: ["checks-failed-twice"]))
        #expect(failed.agent == "codex")
        #expect(failed.model == "gpt-5.5")
        #expect(failed.effort == "xhigh")

        let denied = try Fixtures.resolve(catalog, "build", PlaybookContext(facts: ["not checks-failed"]))
        #expect(denied.agent == "claude")
        #expect(denied.effort == "medium")
    }

    @Test func aPriceRuleReadsTheBundledPriceTable() throws {
        let catalog = try Fixtures.catalog(Fixtures.edited("tiers.standard.claude.model", "opus"))
        let build = try Fixtures.resolve(catalog, "build", PlaybookContext(kind: "code", effortClass: "standard"))
        #expect(build.tier == "cheap")
        #expect(build.model == "haiku")
    }

    @Test func phasesMoveOffProvidersTheCoreCannotRun() throws {
        let catalog = try Fixtures.catalog()
        let read = try Fixtures.resolve(catalog, "read")
        #expect(read.agent == "codex")
        #expect(read.readOnly)
        #expect(read.effort == "low")
        #expect(read.why.contains { $0.contains("held to read-only") }, "\(read.why)")

        let review = try Fixtures.resolve(catalog, "review")
        #expect(review.agent == "codex")
        #expect(review.why.contains { $0.contains("pins claude") }, "\(review.why)")

        let claude = PlaybookContext(explicit: PlaybookExplicit(agent: "claude"))
        #expect(Fixtures.refusal(catalog, "scout", "read", claude)?.contains("read-only") == true)
    }

    @Test func aProviderAletheCannotRunHandsThePhaseToTheNextInOrder() throws {
        var document = Fixtures.edited("providers", ["kimi", "claude", "codex"])
        document = Fixtures.edited("playbooks.scout.phases.2.rules", [["if": "risky", "use": ["provider": "kimi"]]],
                                   in: document)
        let catalog = try Fixtures.catalog(document)
        let build = try Fixtures.resolve(catalog, "build")
        #expect(build.agent == "claude")
        #expect(build.why.contains { $0.contains("kimi comes first") }, "\(build.why)")

        let risky = try Fixtures.resolve(catalog, "build", PlaybookContext(facts: ["risky"]))
        #expect(risky.agent == "claude")
        #expect(risky.why.contains { $0.contains("asks for kimi") }, "\(risky.why)")
    }

    @Test func aPhaseSkipsUnsupportedProvidersInCatalogOrderAndKeepsIsolation() throws {
        var document = Fixtures.edited("providers", ["kimi", "codex", "claude"])
        document = Fixtures.edited("playbooks.scout.phases.2", [
            "id": "build", "role": "builder", "provider": "kimi", "isolate": true,
            "rules": [["if": "risky", "use": ["provider": "gemini"]]],
        ], in: document)
        let loaded = PlaybooksLoaded(document: document, nowMs: 7)
        for facts: OrderedJSON in [[], ["risky"]] {
            let (resolved, run) = try PlaybookTool.delegation(
                loaded, arguments: ["tasks": ["build"], "playbook": "scout", "phase": "build", "facts": facts])
            #expect(resolved["agent"] == "codex")
            #expect(resolved["model"] == "gpt-5.5")
            #expect(resolved["effort"] == "medium")
            #expect(resolved["readOnly"] == false)
            #expect(resolved["isolate"] == true)
            #expect(run.tag.objectValue?["role"] == "builder")
        }
    }

    @Test func aLeadPhaseOrAnUnknownIDIsRefusedWithTheValidOnes() throws {
        let catalog = try Fixtures.catalog()
        #expect(Fixtures.refusal(catalog, "scout", "brief") == "phase brief is the lead's own step: do it yourself")
        let phase = try #require(Fixtures.refusal(catalog, "scout", "ship"))
        #expect(phase.contains("brief (lead), read, build, review"), "\(phase)")
        #expect(Fixtures.refusal(catalog, "nope", "read") == "unknown playbook nope; playbooks: scout")
    }

    @Test func unknownConditionsCountAsFalseAndSaySo() throws {
        let rules: OrderedJSON = [["if": "moon-full", "use": ["tier": "strong"]]]
        let document = Fixtures.edited("playbooks.scout.phases.2.rules", rules)
        let build = try Fixtures.resolve(try Fixtures.catalog(document), "build")
        #expect(build.tier == "standard")
        #expect(build.assumed == ["unknown condition moon-full counts as false"])
    }

    @Test func aDocumentThatCannotBeUsedSaysWhy() throws {
        func refusal(_ loaded: PlaybooksLoaded) -> String {
            do throws(OrchestratorToolError) {
                _ = try loaded.usable()
                return ""
            } catch {
                return error.message
            }
        }
        #expect(refusal(PlaybooksLoaded(document: .null, nowMs: 7)).contains("could not be parsed"))
        #expect(refusal(PlaybooksLoaded(document: ["version": 1], nowMs: 7)).contains("no playbooks mapping"))
        #expect(refusal(PlaybooksLoaded()).contains("still loading"))

        let broken = Fixtures.edited("playbooks.broken", ["phases": [["id": "x", "readOnly": "yes"]]])
        let loaded = PlaybooksLoaded(document: broken, nowMs: 7)
        #expect(loaded.error?.contains("playbook broken was skipped") == true, "\(loaded.error ?? "")")
        let catalog = try loaded.usable()
        #expect(Fixtures.refusal(catalog, "broken", "x")?.contains("could not be read") == true)
    }
}
