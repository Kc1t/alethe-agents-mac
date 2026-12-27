import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private typealias Fixtures = PlaybookFixtures

private func coreWithPlaybooks(_ document: OrderedJSON = Fixtures.document) async -> OrchestratorCore {
    let core = OrchestratorCore()
    await core.setPlaybooks(document)
    return core
}

private func refusal(_ core: OrchestratorCore, _ arguments: OrderedJSONObject) async -> String {
    do {
        _ = try await core.callTool(name: "alethe_delegate", arguments: arguments, planner: nil)
        return ""
    } catch {
        return (error as? OrchestratorToolError)?.message ?? String(describing: error)
    }
}

private let scoutTag: OrderedJSON = [
    "id": "scout", "name": "Scout, then build", "phase": "read", "role": "scout", "tier": "cheap", "profile": "base",
]

@Suite(.timeLimit(.minutes(1))) struct PlaybookToolTests {
    @Test func aReadOnlyPhaseWithoutCodexRefusesToStartAWorker() async throws {
        let core = await coreWithPlaybooks(Fixtures.edited("providers", ["kimi", "claude"]))
        let error = await refusal(core, ["tasks": ["read"], "playbook": "scout", "phase": "read"])
        #expect(error.contains("read-only"), "\(error)")
        #expect(error.contains("codex is not among"), "\(error)")
        #expect(await core.snapshot().jobs.isEmpty)
    }

    @Test func delegatingAPhaseResolvesItAndTagsEveryJob() async throws {
        let core = await coreWithPlaybooks()
        let response = try await core.callTool(name: "alethe_delegate", arguments: [
            "tasks": ["map the parser", "map the lexer", "map the tests"], "cwd": "/tmp",
            "playbook": "scout", "phase": "read", "kind": "research",
        ], planner: nil)
        let summary = try #require(response.objectValue?["playbook"]?.objectValue)
        #expect(summary["agent"] == "codex")
        #expect(summary["readOnly"] == true)
        #expect(summary["effort"] == "low")
        let why = summary["why"]?.arrayValue?.compactMap(\.stringValue) ?? []
        #expect(why.contains { $0.contains("3 tasks") }, "\(why)")

        let jobs = await core.snapshot().jobs
        #expect(jobs.count == 3)
        for job in jobs {
            #expect(job.playbook == scoutTag, "\(job.id)")
            #expect(job.agent == "codex")
            #expect(await core.job(job.id)?.sandbox == "read-only")
            #expect(job.json.objectValue?["playbook"] == scoutTag)
        }
        let saved = try #require(await core.job("job-01"))
        #expect(Job(record: saved.record)?.playbook == scoutTag)
    }

    @Test func aPlaybookCallRefusesARoleAMissingPhaseAndAnUnloadedCatalog() async throws {
        let core = await coreWithPlaybooks()
        let role = await refusal(core, ["tasks": ["x"], "playbook": "scout", "phase": "read", "role": "reviewer"])
        #expect(role.contains("not both"), "\(role)")
        let phase = await refusal(core, ["tasks": ["x"], "playbook": "scout"])
        #expect(phase.contains("phase is required"), "\(phase)")
        let lead = await refusal(core, ["tasks": ["x"], "playbook": "scout", "phase": "brief"])
        #expect(lead.contains("do it yourself"), "\(lead)")
        let kind = await refusal(core, ["tasks": ["x"], "playbook": "scout", "phase": "read", "kind": "poetry"])
        #expect(kind == #"kind must be one of research, code, review, command, scrap, docs, got "poetry""#)
        #expect(await core.snapshot().jobs.isEmpty)

        let unloaded = await refusal(OrchestratorCore(), ["tasks": ["x"], "playbook": "scout", "phase": "read"])
        #expect(unloaded.hasPrefix("playbooks are still loading"), "\(unloaded)")
    }

    @Test func aQueuedPlaybookCallIsRefusedBeforeItCanLoseItsPhase() async throws {
        let core = await coreWithPlaybooks()
        await core.setAgentFitness("codex", AgentFitness(worst: "5h", used: 99))
        let error = await refusal(core, [
            "tasks": ["map the parser"], "cwd": "/tmp", "playbook": "scout", "phase": "read", "queue": true,
        ])
        #expect(error.hasPrefix("queue cannot be combined with playbook"), "\(error)")
        #expect(await core.snapshot().jobs.isEmpty)
        #expect(await core.promptQueue().list().isEmpty)
    }

    @Test func theLiveQuotaMovesAPhaseOffAProviderPastItsThreshold() async throws {
        let core = await coreWithPlaybooks()
        await core.setAgentFitness("claude", AgentFitness(worst: "5h", used: 91))
        let response = try await core.callTool(name: "alethe_delegate", arguments: [
            "tasks": ["write the parser"], "cwd": "/tmp", "playbook": "scout", "phase": "build", "kind": "code",
        ], planner: nil)
        let summary = response.objectValue?["playbook"]?.objectValue
        #expect(summary?["agent"] == "codex")
        #expect(summary?["model"] == "gpt-5.5")
        #expect(await core.snapshot().jobs.first?.agent == "codex")
    }

    @Test func aRestartedWorkerKeepsThePhaseItRanFor() async throws {
        let core = await coreWithPlaybooks()
        _ = try await core.callTool(name: "alethe_delegate", arguments: [
            "tasks": ["map the parser"], "cwd": "/tmp", "playbook": "scout", "phase": "read",
        ], planner: nil)
        let restarted = try await core.restart("job-01")
        let id = try #require(restarted.objectValue?["jobs"]?.arrayValue?.first?.objectValue?["id"]?.stringValue)
        let job = try #require(await core.snapshot().jobs.first { $0.id == id })
        #expect(job.playbook?.objectValue?["phase"] == "read")
        #expect(await core.job(id)?.sandbox == "read-only")
    }

    @Test func thePlaybooksToolListsThemAndResolvesOne() async throws {
        let core = await coreWithPlaybooks()
        let listed = try await core.callTool(name: "alethe_playbooks", arguments: [:], planner: nil)
        let list = try #require(listed.objectValue)
        #expect(list["profile"] == "base")
        #expect(list["providers"] == ["claude", "codex"])
        #expect(list["pickOrder"]?.arrayValue?.first?.objectValue?["playbook"] == "scout")
        let phases = list["playbooks"]?.arrayValue?.first?.objectValue?["phases"]?.arrayValue?.compactMap(\.objectValue)
        #expect(phases?.first?["who"] == "lead")
        #expect(phases?[1]["workers"] == 2)
        #expect(list["source"]?.objectValue?["error"] == .null)
        for phase in phases ?? [] { #expect(phase["rules"] == nil && phase["resolved"] == nil) }

        let one = try await core.callTool(name: "alethe_playbooks", arguments: ["id": "scout"], planner: nil)
        let phasesOfOne = one.objectValue?["phases"]?.arrayValue?.compactMap(\.objectValue)
        let detail = try #require(phasesOfOne)
        #expect(detail[0]["resolved"] == nil)
        #expect(detail[1]["resolved"]?.objectValue?["agent"] == "codex")
        #expect(detail[1]["gate"] == "The scout reports agree.")
        #expect(detail[2]["resolved"]?.objectValue?["model"] == "sonnet")
        #expect(detail[2]["rules"]?.arrayValue?[1].objectValue?["use"] == ["tier": "strong"])
    }

    @Test func aWindowsJobRecordKeepsItsPhaseAndAnEmptyOneStaysEmpty() throws {
        let record: OrderedJSON = [
            "id": "job-04", "plannerId": "pty-1", "agent": "codex", "runId": "run-02", "spec": "map the parser",
            "rules": .null, "playbook": scoutTag, "cwd": "/repo", "status": "done", "sandbox": "read-only",
            "timeoutMs": 900_000, "summary": "mapped",
        ]
        let job = try #require(Job(record: record))
        #expect(job.playbook == scoutTag)
        #expect(Job(record: job.record)?.playbook == scoutTag)
        #expect(job.record.objectValue?["playbook"] == scoutTag)

        let plain = try #require(Job(record: Fixtures.setting(record, ["playbook"], to: .null)))
        #expect(plain.playbook == nil)
        #expect(plain.record.objectValue?["playbook"] == nil)
    }
}
