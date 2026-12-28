import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private let truncatedNote = "\n[diff truncated]\n"
private let diffLimit = 512 * 1024

private func temporaryDirectory(_ tag: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "alethe-light-\(tag)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func quickClaude() -> Launcher {
    let script = #"""
    while IFS= read -r line; do
      printf '{"type":"system","subtype":"init","session_id":"session-%s"}\n' "$$"
      printf '{"type":"result","is_error":false,"result":"ok"}\n'
    done
    """#
    return Launcher(kind: WorkerAgent.claude, program: URL(filePath: "/bin/sh"), arguments: ["-c", script])
}

private func makeCore(
    _ launchers: [Launcher] = [],
    limit: Int = OrchestratorLimits.defaultConcurrency,
    store: OrchestratorJobStore? = nil,
    diff: @escaping @Sendable (String) async -> String? = { _ in nil }
) -> OrchestratorCore {
    var configured = WorkerLaunchers()
    for launcher in launchers { configured.set(launcher) }
    return OrchestratorCore(configuration: .init(
        launchers: configured, concurrencyLimit: limit, store: store, uncommittedDiff: diff,
        terminationGrace: .milliseconds(500)
    ))
}

private actor SnapshotLog {
    private(set) var seen: [OrchestratorSnapshot] = []

    func add(_ snapshot: OrchestratorSnapshot) { seen.append(snapshot) }
}

private func eventually(_ condition: () async -> Bool) async throws -> Bool {
    let deadline = ContinuousClock.now + .seconds(20)
    while ContinuousClock.now < deadline {
        if await condition() { return true }
        try await Task.sleep(for: .milliseconds(10))
    }
    return false
}

private func delegate(_ core: OrchestratorCore, _ tasks: [String], in folder: URL, agent: String = WorkerAgent.codex,
                      planner: String? = nil) async throws {
    _ = try await core.callTool(name: "alethe_delegate", arguments: [
        "cwd": .string(folder.path), "tasks": .array(tasks.map(OrderedJSON.string)), "agent": .string(agent),
    ], planner: planner)
}

private func settleAndAck(_ core: OrchestratorCore, count: Int) async throws {
    let settled = try await eventually {
        let jobs = await core.snapshot().jobs
        return jobs.count == count && jobs.allSatisfy(\.status.settled)
    }
    #expect(settled, "the workers never settled")
    let checked = await core.check(wait: false)
    _ = await core.check(wait: false, ack: checked.objectValue?["ack"]?.uint64Value)
}

@Suite(.timeLimit(.minutes(1))) struct BoardLightTests {
    @Test func aBurstOfChangesReachesTheObserverAsAFewSnapshotsEndingInTheLatest() async throws {
        let core = makeCore()
        let log = SnapshotLog()
        let stream = await core.snapshots(bufferingPolicy: .unbounded)
        let reader = Task { for await snapshot in stream { await log.add(snapshot) } }
        defer { reader.cancel() }
        let initial = try await eventually { await log.seen.count == 1 }
        #expect(initial)

        var quickest = Duration.seconds(60)
        for limit in 2...6 where quickest >= .milliseconds(200) {
            try await Task.sleep(for: .milliseconds(600))
            let started = ContinuousClock.now
            await core.setConcurrencyLimit(limit)
            let arrived = try await eventually { await log.seen.last?.concurrencyLimit == limit }
            #expect(arrived)
            quickest = min(quickest, ContinuousClock.now - started)
        }
        #expect(quickest < .milliseconds(200), "the first change waited for the window")
        let before = await log.seen.count

        for round in 0..<200 { await core.setConcurrencyLimit(1 + round % 16) }
        await core.setConcurrencyLimit(7)
        let latest = try await eventually { await log.seen.last?.concurrencyLimit == 7 }
        #expect(latest, "the latest change never reached the observer")
        try await Task.sleep(for: .milliseconds(400))
        let delivered = await log.seen.count - before
        #expect(await log.seen.last?.concurrencyLimit == 7)
        #expect(delivered < 20, "\(delivered) snapshots for 201 changes")
    }

    @Test func aRestoreKeepsOnlyTheNewest200SettledWorkers() async throws {
        let folder = try temporaryDirectory("evict")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: OrchestratorJobStore.fileName)
        let saved = (1...230).map { number in
            Job(id: OrchestratorID.job(UInt64(number)), plannerID: nil, agent: WorkerAgent.codex, runID: "run-01",
                runLabel: nil, spec: "task \(number)", cwd: folder.path, status: .done)
        }
        let writer = OrchestratorJobStore(url: url)
        writer.persist(jobs: saved, planners: [])
        await writer.flush()

        let core = makeCore(store: OrchestratorJobStore(url: url))
        await core.restore()
        let kept = await core.snapshot().jobs.map(\.id)
        #expect(kept.count == 200, "\(kept.count) settled workers kept")
        #expect(kept.first == OrchestratorID.job(31))
        #expect(kept.last == OrchestratorID.job(230))
    }

    @Test func onlyTheLast32SettledWorkersKeepTheirDiff() async throws {
        let folder = try temporaryDirectory("diffs")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore([quickClaude()], limit: 16, diff: { _ in "+one line" })
        try await delegate(core, (1...40).map { "task \($0)" }, in: folder, agent: WorkerAgent.claude)
        try await settleAndAck(core, count: 40)
        let ids = (1...40).map { OrchestratorID.job(UInt64($0)) }
        await core.release(ids)

        var diffs: [String?] = []
        for id in ids { diffs.append(await core.job(id)?.diff) }
        let kept = zip(ids, diffs).compactMap { id, diff in diff == nil ? nil : id }
        #expect(kept == Array(ids.suffix(32)), "kept the diffs of \(kept)")
        #expect(await core.snapshot().jobs.filter(\.hasDiff).map(\.id) == Array(ids.suffix(32)))
        #expect(await core.job(OrchestratorID.job(40))?.diff == "+one line", "a short diff is kept whole")
        await core.shutdown()
    }

    @Test func aLongDiffIsCutOnACharacterBoundaryAndMarked() async throws {
        let folder = try temporaryDirectory("long-diff")
        defer { try? FileManager.default.removeItem(at: folder) }
        let long = "a" + String(repeating: "é", count: diffLimit)
        let core = makeCore([quickClaude()], diff: { _ in long })
        try await delegate(core, ["change everything"], in: folder, agent: WorkerAgent.claude)
        try await settleAndAck(core, count: 1)

        let diff = try #require(await core.job(OrchestratorID.job(1))?.diff)
        #expect(diff.hasSuffix(truncatedNote), "the cut is not marked")
        #expect(diff.utf8.count <= diffLimit + truncatedNote.utf8.count, "\(diff.utf8.count) bytes kept")
        #expect(diff.dropLast(truncatedNote.count).dropFirst().allSatisfy { $0 == "é" }, "a character was split")
        await core.shutdown()
    }

    @Test func theSamePlannerSendingAFailedTaskAgainHidesTheWorkerThatFailed() async throws {
        let folder = try temporaryDirectory("redo")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore()
        await core.registerPlanner(Planner(id: "pty-1", label: "lead", agent: WorkerAgent.claude))
        await core.registerPlanner(Planner(id: "pty-2", label: "other", agent: WorkerAgent.claude))

        try await delegate(core, ["fix the parser"], in: folder, planner: "pty-1")
        try await settleAndAck(core, count: 1)
        try await delegate(core, ["fix the parser"], in: folder, planner: "pty-2")
        try await settleAndAck(core, count: 2)
        let other = await core.snapshot().jobs
        #expect(other.first?.json.objectValue?["supersededBy"] == nil, "another planner's task is its own")

        try await delegate(core, ["fix the parser"], in: folder, planner: "pty-1")
        try await settleAndAck(core, count: 3)
        let snapshot = await core.snapshot()
        let objects = snapshot.jobs.map { $0.json.objectValue ?? [:] }
        #expect(objects.map { $0["supersededBy"] } == ["job-03", nil, nil])

        let lead = PlannerGroup.group(jobs: snapshot.jobs, planners: snapshot.planners).first { $0.id == "pty-1" }
        #expect(lead?.jobs.map(\.id) == ["job-03"])
        #expect(lead?.runs.map(\.id) == ["run-03"])
        #expect(lead?.counts == RunCounts([.failed: 1]))
    }

    @Test func aFinishedWorkerKeepsItsPlaceWhenItsTaskIsSentAgain() async throws {
        let folder = try temporaryDirectory("redo-done")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore([quickClaude()])
        try await delegate(core, ["fix the parser"], in: folder, agent: WorkerAgent.claude)
        try await settleAndAck(core, count: 1)
        try await delegate(core, ["fix the parser"], in: folder, agent: WorkerAgent.claude)
        try await settleAndAck(core, count: 2)
        let objects = await core.snapshot().jobs.map { $0.json.objectValue ?? [:] }
        #expect(objects.map { $0["supersededBy"] } == [nil, nil])
        await core.shutdown()
    }

    @Test func whoTookATaskOverSurvivesARestart() throws {
        let restored = try #require(Job(record: ["id": "job-01", "status": "failed", "supersededBy": "job-02"]))
        #expect(restored.record.objectValue?["supersededBy"] == "job-02")
        #expect(restored.snapshot(nowMs: 0).json.objectValue?["supersededBy"] == "job-02")
        let plain = try #require(Job(record: ["id": "job-03"]))
        #expect(plain.record.objectValue?["supersededBy"] == nil)
        #expect(plain.snapshot(nowMs: 0).json.objectValue?["supersededBy"] == nil)
    }
}
