import AletheGit
import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private let gitEnvironment = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]

private func temporaryDirectory(_ tag: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "alethe-codex-\(tag)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func scriptedCodex(in folder: URL, thread: String, turn: String, other: String = "") throws -> Launcher {
    let script = folder.appending(path: "scripted-codex.sh")
    try """
    n=0
    answers="\(folder.appending(path: "answers.txt").path)"
    while IFS= read -r line; do
      case "$line" in
        *'"method":"thread/start"'*|*'"method":"thread/resume"'*)
          \(thread) ;;
        *'"method":"turn/start"'*)
          n=$((n+1))
          id=$(printf '%s' "$line" | sed -n 's/^{"id":\\([0-9]*\\),.*/\\1/p')
          \(turn) ;;
        *'"result"'*|*'"error"'*)
          printf '%s\\n' "$line" >> "$answers"
          \(other) ;;
      esac
    done
    """.write(to: script, atomically: true, encoding: .utf8)
    return Launcher(kind: WorkerAgent.codex, program: URL(filePath: "/bin/sh"), arguments: [script.path])
}

private let openThread = #"printf '{"id":2,"result":{"thread":{"id":"thread-1"}}}\n'"#

private func finishTurn(_ turn: String) -> String {
    #"""
    printf '{"method":"turn/started","params":{"turn":{"id":"turn-%s"}}}\n' "$n"
              printf '{"method":"item/completed","params":{"item":{"type":"agentMessage","text":"half done"}}}\n'
              printf '{"method":"turn/completed","params":{"turn":\#(turn)}}\n'
    """#
}

private func makeCore(_ launcher: Launcher) -> OrchestratorCore {
    var configured = WorkerLaunchers()
    configured.set(launcher)
    return OrchestratorCore(configuration: .init(
        launchers: configured,
        uncommittedDiff: { _ in nil },
        terminationGrace: .milliseconds(500),
        worktrees: GitWorktrees(runner: GitRunner(environment: gitEnvironment))
    ))
}

private func call(_ core: OrchestratorCore, _ name: String, _ arguments: OrderedJSON) async throws
    -> OrderedJSONObject {
    let body: OrderedJSON = [
        "jsonrpc": "2.0", "id": 10, "method": "tools/call",
        "params": ["name": .string(name), "arguments": arguments],
    ]
    let raw = try #require(await OrchestratorMCP.handle(body: body.compactRendered(), planner: nil, handler: core))
    let result = try #require(try OrderedJSON.parse(raw).objectValue?["result"]?.objectValue)
    let text = try #require(result["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue)
    if result["isError"] == true { return ["error": .string(text)] }
    return (try? OrderedJSON.parse(text).objectValue) ?? ["raw": .string(text)]
}

private func waitForJob(_ core: OrchestratorCore, _ condition: (Job) -> Bool) async throws -> Job {
    let deadline = ContinuousClock.now + .seconds(5)
    while ContinuousClock.now < deadline {
        if let job = await core.job("job-01"), condition(job) { return job }
        try await Task.sleep(for: .milliseconds(50))
    }
    Issue.record("job-01 never reached the expected state")
    return try #require(await core.job("job-01"))
}

private func answers(in folder: URL) -> [String] {
    let text = (try? String(contentsOf: folder.appending(path: "answers.txt"), encoding: .utf8)) ?? ""
    return text.split(separator: "\n").map(String.init)
}

private func delegate(_ core: OrchestratorCore, in folder: URL, asking: Bool = false) async throws {
    _ = try await call(core, "alethe_delegate", [
        "tasks": ["do it"], "cwd": .string(folder.path), "askForApproval": .bool(asking),
    ])
}

func codexTurnDone(_ summary: String) -> CodexWorkerEvent {
    .turnEnded(CodexTurnEnd(status: .done, outcome: "succeeded", summary: summary))
}

private struct TurnCase {
    let turn: String
    let status: JobStatus
    let outcome: String
    let summary: String
}

@Suite(.timeLimit(.minutes(1))) struct CodexFailureTests {
    @Test func aTurnIsJudgedByItsStatusNotItsMethod() async throws {
        let cases = [
            TurnCase(turn: #"{"id":"t","status":"completed"}"#, status: .done, outcome: "succeeded",
                     summary: "half done"),
            TurnCase(turn: #"{"id":"t","status":"failed","error":{"message":"boom"}}"#, status: .failed,
                     outcome: "failed", summary: "the turn failed: boom\n\nhalf done"),
            TurnCase(turn: #"{"id":"t","status":"interrupted"}"#, status: .cancelled, outcome: "interrupted",
                     summary: "half done"),
        ]
        for entry in cases {
            let turn = entry.turn
            let folder = try temporaryDirectory("outcome")
            defer { try? FileManager.default.removeItem(at: folder) }
            let core = makeCore(try scriptedCodex(in: folder, thread: openThread, turn: finishTurn(turn)))
            try await delegate(core, in: folder)
            let job = try await waitForJob(core) { $0.settled }
            #expect(job.status == entry.status, "\(turn)")
            #expect(job.outcome == entry.outcome, "\(turn)")
            #expect(job.report == entry.summary, "\(turn)")
            await core.shutdown()
        }
    }

    @Test func aThreadCodexWillNotOpenFailsAtOnce() async throws {
        let folder = try temporaryDirectory("thread")
        defer { try? FileManager.default.removeItem(at: folder) }
        let refuse = #"printf '{"id":2,"error":{"code":-32600,"message":"unknown model"}}\n'"#
        let core = makeCore(try scriptedCodex(in: folder, thread: refuse, turn: ":"))
        try await delegate(core, in: folder)
        let job = try await waitForJob(core) { $0.settled }
        #expect(job.status == .failed)
        #expect(job.outcome == "start-failed")
        #expect(job.report == "codex did not start the worker: unknown model")
        await core.shutdown()
    }

    @Test func aFirstTurnCodexRefusesFailsAtOnce() async throws {
        let folder = try temporaryDirectory("first")
        defer { try? FileManager.default.removeItem(at: folder) }
        let refuse = #"printf '{"id":3,"error":{"message":"effort not allowed"}}\n'"#
        let core = makeCore(try scriptedCodex(in: folder, thread: openThread, turn: refuse))
        try await delegate(core, in: folder)
        let job = try await waitForJob(core) { $0.settled }
        #expect(job.status == .failed)
        #expect(job.outcome == "start-failed")
        #expect(job.report == "codex did not start the worker: effort not allowed")
        await core.shutdown()
    }

    @Test func aFollowUpTurnCodexRefusesIsASendFailure() async throws {
        let folder = try temporaryDirectory("send")
        defer { try? FileManager.default.removeItem(at: folder) }
        let turn = """
        if [ "$n" -eq 1 ]; then
                    \(finishTurn(#"{"id":"t","status":"completed"}"#))
                  else
                    printf '{"id":%s,"error":{"message":"thread is busy"}}\\n' "$id"
                  fi
        """
        let core = makeCore(try scriptedCodex(in: folder, thread: openThread, turn: turn))
        try await delegate(core, in: folder)
        _ = try await waitForJob(core) { $0.status == .done }
        let sent = try await call(core, "alethe_send", ["jobId": "job-01", "message": "again"])
        #expect(sent["sent"] == "job-01", "\(sent)")
        let job = try await waitForJob(core) { $0.settled }
        #expect(job.status == .failed)
        #expect(job.outcome == "send-failed")
        #expect(job.report == "codex refused the next turn: thread is busy")
        await core.shutdown()
    }

    @Test func abortGoesToCodexAsCancel() async throws {
        let folder = try temporaryDirectory("abort")
        defer { try? FileManager.default.removeItem(at: folder) }
        let ask = #"""
        printf '{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}\n'
                  printf '{"id":77,"method":"item/commandExecution/requestApproval","params":{"command":"rm -rf x"}}\n'
        """#
        let end = #"printf '{"method":"turn/completed","params":{"turn":{"id":"turn-1","status":"interrupted"}}}\n'"#
        let core = makeCore(try scriptedCodex(in: folder, thread: openThread, turn: ask, other: end))
        try await delegate(core, in: folder, asking: true)
        _ = try await waitForJob(core) { $0.status == .blocked }
        let answered = try await call(core, "alethe_answer", ["jobId": "job-01", "decision": "abort"])
        #expect(answered["answered"] == "job-01", "\(answered)")
        _ = try await waitForJob(core) { $0.settled }
        #expect(answers(in: folder) == [#"{"id":77,"result":{"decision":"cancel"}}"#])
        await core.shutdown()
    }

    @Test func aPermissionsRequestWaitsForItsOwnAnswer() async throws {
        let folder = try temporaryDirectory("permissions")
        defer { try? FileManager.default.removeItem(at: folder) }
        let ask = #"""
        printf '{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}\n'
                  printf '{"id":78,"method":"item/permissions/requestApproval","params":{"reason":"needs the network",\#
        "permissions":{"network":{"enabled":true}}}}\n'
        """#
        let end = #"printf '{"method":"turn/completed","params":{"turn":{"id":"turn-1","status":"completed"}}}\n'"#
        let core = makeCore(try scriptedCodex(in: folder, thread: openThread, turn: ask, other: end))
        try await delegate(core, in: folder, asking: true)
        let blocked = try await waitForJob(core) { $0.status == .blocked || $0.settled }
        #expect(blocked.status == .blocked)
        #expect(blocked.pending?.objectValue?["kind"] == "permissions")
        #expect(blocked.pending?.objectValue?["reason"] == "needs the network")
        _ = try await call(core, "alethe_answer", ["jobId": "job-01", "decision": "acceptForSession"])
        _ = try await waitForJob(core) { $0.settled }
        let granted = #"{"id":78,"result":{"permissions":{"network":{"enabled":true}},"scope":"session"}}"#
        #expect(answers(in: folder) == [granted])
        await core.shutdown()
    }

    @Test func permissionsGetTheirOwnAnswerAndCommandsTheDecision() throws {
        let asked = #"{"id":5,"method":"item/permissions/requestApproval","params":"#
            + #"{"permissions":{"network":{"enabled":true}}}}"#
        let expected = [
            "accept": #"{"id":5,"result":{"permissions":{"network":{"enabled":true}},"scope":"turn"}}"#,
            "acceptForSession": #"{"id":5,"result":{"permissions":{"network":{"enabled":true}},"scope":"session"}}"#,
            "decline": #"{"id":5,"result":{"permissions":{}}}"#,
            "abort": #"{"id":5,"result":{"permissions":{}}}"#,
        ]
        for (decision, answer) in expected {
            var session = CodexWorkerSession(jobID: "job-01", cwd: "/tmp/w", firstTurn: "go")
            #expect(session.receive(line: asked).outgoing.isEmpty, "a permissions request is held, not refused")
            #expect(try session.answer(decision).compactRendered() == answer, "\(decision)")
        }
        let command = #"{"id":6,"method":"item/commandExecution/requestApproval","params":{"command":"ls"}}"#
        for (decision, sent) in [("decline", "decline"), ("abort", "cancel"), ("cancel", "cancel")] {
            var session = CodexWorkerSession(jobID: "job-01", cwd: "/tmp/w", firstTurn: "go")
            _ = session.receive(line: command)
            #expect(try session.answer(decision).compactRendered() == #"{"id":6,"result":{"decision":"\#(sent)"}}"#)
        }
    }

    @Test func everyTurnCarriesTheWorkersOwnApprovalPolicy() throws {
        let granular: OrderedJSON = ["granular": ["sandbox_approval": true]]
        var session = CodexWorkerSession(jobID: "job-01", cwd: "/tmp/w", firstTurn: "go", approvalPolicy: granular)
        let opened = session.receive(line: #"{"id":2,"result":{"thread":{"id":"thread-1"}}}"#)
        let first = try #require(opened.outgoing.first?.objectValue?["params"]?.objectValue)
        #expect(first["approvalPolicy"] == granular)
        let next = try session.startTurn("more")
        #expect(next.objectValue?["params"]?.objectValue?["approvalPolicy"] == granular)
        #expect(session.turnRequestID == next.objectValue?["id"]?.intValue)
        let accepted = #"{"id":\#(session.nextRequestID),"result":{}}"#
        #expect(session.receive(line: accepted).events.isEmpty)
        #expect(session.turnRequestID == nil)
    }
}
