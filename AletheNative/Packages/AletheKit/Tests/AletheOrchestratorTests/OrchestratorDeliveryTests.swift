import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private func temporaryDirectory(_ tag: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "alethe-deliver-\(tag)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func pacedCodexLauncher(in folder: URL) throws -> Launcher {
    let script = folder.appending(path: "paced-codex.sh")
    try """
    while IFS= read -r line; do
      case "$line" in
        *'"method":"thread/start"'*)
          printf '{"id":2,"result":{"thread":{"id":"thread-%s"}}}\\n' "$$" ;;
        *'"method":"turn/start"'*)
          case "$line" in *SLOWTASK*) sleep 30 ;; *PAUSETASK*) sleep 1 ;; esac
          printf '{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}\\n'
          printf '{"method":"item/completed","params":{"item":{"type":"agentMessage","text":"done"}}}\\n'
          printf '{"method":"turn/completed","params":{}}\\n' ;;
      esac
    done
    """.write(to: script, atomically: true, encoding: .utf8)
    return Launcher(kind: WorkerAgent.codex, program: URL(filePath: "/bin/sh"), arguments: [script.path])
}

private func askingCodexLauncher(in folder: URL) throws -> Launcher {
    let script = folder.appending(path: "asking-codex.sh")
    try """
    while IFS= read -r line; do
      case "$line" in
        *'"method":"thread/start"'*)
          printf '{"id":2,"result":{"thread":{"id":"thread-ask"}}}\\n' ;;
        *'"method":"turn/start"'*)
          printf '{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}\\n'
          printf '{"id":77,"method":"item/commandExecution/requestApproval","params":{"command":"touch x",\
    "cwd":"/tmp","reason":"needs a file"}}\\n' ;;
        *'"id":77'*)
          decision=$(printf '%s' "$line" | sed -n 's/.*"decision":"\\([^"]*\\)".*/\\1/p')
          printf '{"method":"item/completed","params":{"item":{"type":"agentMessage","text":"%s"}}}\\n' "$decision"
          printf '{"method":"turn/completed","params":{}}\\n' ;;
      esac
    done
    """.write(to: script, atomically: true, encoding: .utf8)
    return Launcher(kind: WorkerAgent.codex, program: URL(filePath: "/bin/sh"), arguments: [script.path])
}

private func makeCore(_ launchers: [Launcher] = []) -> OrchestratorCore {
    var configured = WorkerLaunchers()
    for launcher in launchers { configured.set(launcher) }
    return OrchestratorCore(configuration: .init(
        launchers: configured, uncommittedDiff: { _ in nil }, terminationGrace: .milliseconds(500)
    ))
}

private func call(
    _ core: OrchestratorCore, _ name: String, _ arguments: OrderedJSON, planner: String? = nil
) async throws -> OrderedJSONObject {
    let body: OrderedJSON = [
        "jsonrpc": "2.0", "id": 10, "method": "tools/call",
        "params": ["name": .string(name), "arguments": arguments],
    ]
    let raw = try #require(await OrchestratorMCP.handle(body: body.compactRendered(), planner: planner, handler: core))
    let result = try #require(try OrderedJSON.parse(raw).objectValue?["result"]?.objectValue)
    let text = try #require(result["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue)
    if result["isError"] == true { return ["error": .string(text)] }
    return (try? OrderedJSON.parse(text).objectValue) ?? ["raw": .string(text)]
}

private func deliveries(_ checked: OrderedJSONObject) -> [OrderedJSONObject] {
    checked["deliveries"]?.arrayValue?.compactMap(\.objectValue) ?? []
}

private func listed(_ status: OrderedJSONObject, _ key: String) -> [OrderedJSONObject] {
    status[key]?.arrayValue?.compactMap(\.objectValue) ?? []
}

private func schemaProperties(_ name: String) -> OrderedJSONObject? {
    let tools = OrchestratorMCP.tools.arrayValue?.compactMap(\.objectValue) ?? []
    let tool = tools.first(where: { $0["name"]?.stringValue == name })
    return tool?["inputSchema"]?.objectValue?["properties"]?.objectValue
}

private func settle(_ core: OrchestratorCore, _ ids: [String]) async throws {
    let deadline = ContinuousClock.now + .seconds(20)
    while ContinuousClock.now < deadline {
        let jobs = await core.snapshot().jobs
        if ids.allSatisfy({ id in jobs.first { $0.id == id }?.status.settled == true }) { return }
        try await Task.sleep(for: .milliseconds(20))
    }
    Issue.record("\(ids) never settled")
}

@Suite(.timeLimit(.minutes(1))) struct OrchestratorDeliveryTests {
    @Test func aPlannerCollectsOnlyItsOwnDeliveriesAndWaitsOnlyOnItsOwnWorkers() async throws {
        let folder = try temporaryDirectory("own")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore([try pacedCodexLauncher(in: folder)])
        let cwd = OrderedJSON.string(folder.path)
        _ = try await call(core, "alethe_delegate", ["tasks": ["a"], "cwd": cwd], planner: "planner-a")
        _ = try await call(core, "alethe_delegate", ["tasks": ["b", "SLOWTASK"], "cwd": cwd], planner: "planner-b")
        try await settle(core, ["job-01", "job-02"])

        let checked = try await call(core, "alethe_check", ["wait": true, "timeoutMs": 2000], planner: "planner-a")
        #expect(deliveries(checked).compactMap { $0["jobId"]?.stringValue } == ["job-01"], "\(checked)")
        #expect(checked["workersStillBusy"] == 0, "another planner's worker: \(checked)")
        #expect(checked["note"] == "every worker settled", "\(checked)")

        let acked = try await call(core, "alethe_check", ["ack": checked["ack"] ?? .null], planner: "planner-a")
        #expect(deliveries(acked).isEmpty, "\(acked)")

        let other = try await call(core, "alethe_check", [:], planner: "planner-b")
        #expect(deliveries(other).compactMap { $0["jobId"]?.stringValue } == ["job-02"],
                "an ack must not drop another planner's: \(other)")
        #expect(other["workersStillBusy"] == 1, "\(other)")
        #expect(other["note"] == "timed out with workers still running: call alethe_check again", "\(other)")
        await core.shutdown()
    }

    @Test func aDeliveryComesBackMarkedRepeatUntilItIsAcknowledged() async throws {
        let folder = try temporaryDirectory("repeat")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore([try pacedCodexLauncher(in: folder)])
        _ = try await call(core, "alethe_delegate", ["tasks": ["first"], "cwd": .string(folder.path)])

        let first = try await call(core, "alethe_check", ["wait": true, "timeoutMs": 10000])
        #expect(deliveries(first).compactMap { $0["repeat"]?.boolValue } == [false], "\(first)")
        let seq = try #require(deliveries(first).first?["seq"])
        #expect(first["ack"] == seq, "\(first)")

        let again = try await call(core, "alethe_check", [:])
        #expect(deliveries(again).compactMap { $0["seq"] } == [seq],
                "a response that never arrived loses nothing: \(again)")
        #expect(deliveries(again).compactMap { $0["repeat"]?.boolValue } == [true], "\(again)")

        _ = try await call(core, "alethe_delegate", ["tasks": ["PAUSETASK"], "cwd": .string(folder.path)])
        let started = ContinuousClock.now
        let news = try await call(core, "alethe_check", ["wait": true, "untilAllSettled": false, "timeoutMs": 10000])
        #expect(ContinuousClock.now - started > .milliseconds(500), "a repeat is not news: \(news)")
        #expect(deliveries(news).compactMap { $0["repeat"]?.boolValue } == [true, false], "\(news)")

        let done = try await call(core, "alethe_check", ["ack": news["ack"] ?? .null])
        #expect(deliveries(done).isEmpty, "\(done)")
        #expect(done["ack"] == OrderedJSON.null, "\(done)")
        await core.shutdown()
    }

    @Test func aBlockedWorkerEndsTheWaitWithItsQuestionWhichLeavesOnceAnswered() async throws {
        let folder = try temporaryDirectory("blocked")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore([try askingCodexLauncher(in: folder)])
        _ = try await call(core, "alethe_delegate", [
            "tasks": ["make a file"], "cwd": .string(folder.path), "askForApproval": true,
        ])

        let started = ContinuousClock.now
        let asked = try await call(core, "alethe_check", ["wait": true, "timeoutMs": 20000])
        #expect(ContinuousClock.now - started < .seconds(10), "a question ends the wait: \(asked)")
        let question = try #require(deliveries(asked).first, "\(asked)")
        #expect(question["type"] == "worker_blocked")
        #expect(question["jobId"] == "job-01")
        #expect(question["outcome"] == "blocked")
        #expect(question["text"] == """
            job-01 is blocked asking to run `touch x` in /tmp (needs a file). Answer with alethe_answer: accept, \
            acceptForSession, decline, or cancel to end its turn.
            """)
        #expect(asked["workersStillBusy"] == 1, "\(asked)")
        #expect(asked["note"]
            == "a worker is blocked on a question: answer it with alethe_answer, then call alethe_check again")

        _ = try await call(core, "alethe_answer", ["jobId": "job-01", "decision": "acceptForSession"])
        let answered = try await call(core, "alethe_check", ["wait": true, "timeoutMs": 10000])
        #expect(deliveries(answered).compactMap { $0["type"]?.stringValue } == ["worker_done"],
                "the answered question is gone: \(answered)")
        #expect(deliveries(answered).compactMap { $0["text"]?.stringValue } == ["acceptForSession"], "\(answered)")
        #expect(answered["note"] == "every worker settled", "\(answered)")
        await core.shutdown()
    }

    @Test func releasingABlockedWorkerTakesItsQuestionAway() async throws {
        let folder = try temporaryDirectory("released")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore([try askingCodexLauncher(in: folder)])
        _ = try await call(core, "alethe_delegate", [
            "tasks": ["make a file"], "cwd": .string(folder.path), "askForApproval": true,
        ])
        let asked = try await call(core, "alethe_check", ["wait": true, "timeoutMs": 20000])
        #expect(deliveries(asked).first?["type"] == "worker_blocked", "\(asked)")
        _ = try await call(core, "alethe_release", ["jobIds": ["job-01"]])
        let checked = try await call(core, "alethe_check", ["wait": true, "timeoutMs": 5000])
        #expect(!deliveries(checked).contains { $0["type"] == "worker_blocked" }, "\(checked)")
        #expect(checked["note"] == "every worker settled", "\(checked)")
        await core.shutdown()
    }

    @Test func theStatusListsOnlyTheCallersWorkersAndPlannerUnlessAll() async throws {
        let folder = try temporaryDirectory("status")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore()
        for number in 0..<30 {
            await core.registerPlanner(Planner(id: "other-\(number)", label: "other", agent: "codex"))
        }
        await core.registerPlanner(Planner(id: "me", label: "lead", agent: "claude"))
        let long = String(repeating: "x", count: 300)
        let tasks = OrderedJSON.array((1...12).map { .string("\($0) \(long)") })
        _ = try await call(core, "alethe_delegate", ["tasks": tasks, "cwd": .string(folder.path)], planner: "me")
        let theirs: OrderedJSON = ["tasks": ["theirs"], "cwd": .string(folder.path)]
        _ = try await call(core, "alethe_delegate", theirs, planner: "other-1")
        try await settle(core, (1...13).map { OrchestratorID.job(UInt64($0)) })

        let mine = try await call(core, "alethe_status", [:], planner: "me")
        let jobs = listed(mine, "jobs")
        #expect(jobs.count == 10, "only the most recent settled workers: \(jobs.map { $0["id"] })")
        #expect(jobs.allSatisfy { $0["plannerId"] == "me" }, "\(mine)")
        #expect(jobs.first?["id"] == "job-03", "the oldest settled ones are left out")
        #expect(mine["omitted"] == 3, "\(mine)")
        let spec = try #require(jobs.first?["spec"]?.stringValue)
        #expect(spec.unicodeScalars.count == 241 && spec.hasSuffix("…"), "a long brief is trimmed: \(spec)")
        #expect(listed(mine, "planners").compactMap { $0["id"]?.stringValue } == ["me"], "\(mine)")
        #expect(mine["omittedPlanners"] == 30, "\(mine)")

        let all = try await call(core, "alethe_status", ["all": true], planner: "me")
        #expect(listed(all, "jobs").count == 13, "\(all)")
        #expect(all["omitted"] == 0, "\(all)")
        let planners = listed(all, "planners")
        #expect(planners.count == 20, "\(planners)")
        #expect(planners.first?["id"] == "me", "the caller comes first")
        #expect(planners.dropFirst().first?["id"] == "other-29", "then the most recent")
        #expect(all["omittedPlanners"] == 11, "\(all)")
        await core.shutdown()
    }

    @Test func theCheckAndStatusSchemasTakeAckAndAll() throws {
        #expect(schemaProperties("alethe_check")?["ack"]?.objectValue?["type"] == "number")
        #expect(schemaProperties("alethe_status")?["all"]?.objectValue?["type"] == "boolean")
        let timeout = try #require(schemaProperties("alethe_check")?["timeoutMs"]?.objectValue?["description"])
        #expect(timeout.stringValue?.contains("45000") == true, "\(timeout)")
    }
}

@Suite(.timeLimit(.minutes(2))) struct OrchestratorCheckCeilingTests {
    @Test func aWaitNeverOutlastsFortyFiveSeconds() async throws {
        let folder = try temporaryDirectory("ceiling")
        defer { try? FileManager.default.removeItem(at: folder) }
        let silent = Launcher(kind: WorkerAgent.codex, program: URL(filePath: "/bin/sleep"), arguments: ["120"])
        let core = makeCore([silent])
        let hang: OrderedJSON = ["tasks": ["hang"], "cwd": .string(folder.path), "timeoutSeconds": 0]
        _ = try await call(core, "alethe_delegate", hang)

        let started = ContinuousClock.now
        let checked = try await call(core, "alethe_check", ["wait": true, "timeoutMs": 90000])
        let waited = ContinuousClock.now - started
        #expect(waited >= .seconds(40) && waited < .seconds(50), "the client drops a call past 45 s: \(waited)")
        #expect(checked["workersStillBusy"] == 1, "\(checked)")
        #expect(checked["note"] == "timed out with workers still running: call alethe_check again", "\(checked)")
        await core.shutdown()
    }
}
