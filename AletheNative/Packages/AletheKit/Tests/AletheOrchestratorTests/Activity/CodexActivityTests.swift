import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

@Suite struct CodexActivityTests {
    private typealias Fixture = ActivityFixture

    @Test func aCodexMessageGrowsWithItsDeltasInOneItem() {
        var buffer = WorkerActivityBuffer()
        Fixture.codex(&buffer, Fixture.notify("item/started", [
            "item": ["type": "agentMessage", "id": "msg_1", "text": "", "phase": "commentary"], "turnId": "t1",
        ]))
        #expect(buffer.items.isEmpty)
        for delta in ["I", "\u{2019}ll", " run", " the tests"] {
            let params: OrderedJSON = ["itemId": "msg_1", "delta": .string(delta)]
            Fixture.codex(&buffer, Fixture.notify("item/agentMessage/delta", params))
        }
        #expect(buffer.items.count == 1)
        #expect(buffer.item("msg_1")?.kind == .message)
        #expect(buffer.item("msg_1")?.text == "I\u{2019}ll run the tests")
        Fixture.codex(&buffer, Fixture.notify("item/completed", [
            "item": ["type": "agentMessage", "id": "msg_1", "text": "I\u{2019}ll run the tests.\n"],
        ]))
        #expect(buffer.items.count == 1)
        #expect(buffer.item("msg_1")?.text == "I\u{2019}ll run the tests.")
        #expect(buffer.item("msg_1")?.seq == 1)
    }

    @Test func aCodexCommandStreamsItsOutputAndEndsWithItsExitCode() {
        var buffer = WorkerActivityBuffer()
        let command = #""C:\\Users\\me\\AppData\\Local\\Microsoft\\WindowsApps\\pwsh.exe""#
            + " -Command 'echo hello-activity'"
        var started: OrderedJSONObject = [
            "type": "commandExecution", "id": "exec-1", "command": .string(command), "cwd": .string(Fixture.cwd),
            "status": "inProgress", "commandActions": [["type": "unknown", "command": "echo hello-activity"]],
            "aggregatedOutput": .null, "exitCode": .null,
        ]
        Fixture.codex(&buffer, Fixture.notify("item/started", ["item": .object(started)]))
        let running = buffer.item("exec-1")
        #expect(running?.kind == .command && running?.text == "echo hello-activity")
        #expect(running?.state == .running && running?.exitCode == nil)

        for delta in ["hello-", "activity\r", "\n"] {
            Fixture.codex(&buffer, Fixture.notify("item/commandExecution/outputDelta", [
                "itemId": "exec-1", "delta": .string(delta),
            ]))
        }
        #expect(buffer.item("exec-1")?.detail == "hello-activity\n")

        started["status"] = "completed"
        started["exitCode"] = 0
        started["aggregatedOutput"] = "hello-activity\r\n"
        Fixture.codex(&buffer, Fixture.notify("item/completed", ["item": .object(started)]))
        let done = buffer.item("exec-1")
        #expect(done?.state == .done && done?.exitCode == 0 && done?.detail == "hello-activity")

        Fixture.codex(&buffer, Fixture.notify("item/completed", [
            "item": [
                "type": "commandExecution", "id": "exec-2", "command": "/bin/bash -lc 'exit 3'", "status": "failed",
                "commandActions": [], "aggregatedOutput": .null, "exitCode": 3,
            ],
        ]))
        let failed = buffer.item("exec-2")
        #expect(failed?.text == "exit 3" && failed?.state == .failed && failed?.exitCode == 3)
        #expect(failed?.detail == nil)
    }

    @Test func aCodexFileChangeNamesItsPathsAndTheirKinds() {
        var buffer = WorkerActivityBuffer()
        let changes: OrderedJSON = [
            ["path": #"D:\work\app\src\a.ts"#, "kind": ["type": "update", "move_path": .null], "diff": ""],
            ["path": #"D:\work\app\src\b.ts"#, "kind": ["type": "add"], "diff": ""],
            ["path": #"D:\work\app\src\c.ts"#, "kind": ["type": "delete"], "diff": ""],
            [
                "path": #"D:\work\app\old.ts"#, "kind": ["type": "update", "move_path": #"D:\work\app\new.ts"#],
                "diff": "",
            ],
        ]
        var patch: OrderedJSONObject = [
            "type": "fileChange", "id": "patch-1", "changes": changes, "status": "inProgress",
        ]
        Fixture.codex(&buffer, Fixture.notify("item/started", ["item": .object(patch)]))
        let running = buffer.item("patch-1")
        #expect(running?.kind == .file)
        #expect(running?.text == #"src\a.ts, src\b.ts (+2)"#)
        #expect(running?.detail == #"update src\a.ts"# + "\n" + #"add src\b.ts"# + "\n" + #"delete src\c.ts"#
            + "\nupdate old.ts → new.ts")
        #expect(running?.state == .running)

        patch["status"] = "completed"
        Fixture.codex(&buffer, Fixture.notify("item/completed", ["item": .object(patch)]))
        #expect(buffer.item("patch-1")?.state == .done)
        #expect(buffer.items.count == 1)
    }

    @Test func aCodexPlanIsOneItemUpdatedInPlace() {
        var buffer = WorkerActivityBuffer()
        let steps = ["Read the code", "Write the fix", "Add a test", "Run the tests", "Report"]
        func plan(_ statuses: [String]) -> OrderedJSON {
            let entries = zip(steps, statuses).map { OrderedJSON.object(["step": .string($0), "status": .string($1)]) }
            return Fixture.notify("turn/plan/updated", ["turnId": "t1", "explanation": .null, "plan": .array(entries)])
        }
        Fixture.codex(&buffer, plan(["completed", "completed", "inProgress", "pending", "pending"]))
        let first = buffer.item(ActivityLimits.planID)
        #expect(first?.kind == .plan)
        #expect(first?.text == "2/5 · Add a test")
        #expect(first?.detail == "✓ Read the code\n✓ Write the fix\n• Add a test\n• Run the tests\n• Report")

        Fixture.codex(&buffer, plan(Array(repeating: "completed", count: 5)))
        #expect(buffer.items.count == 1)
        #expect(buffer.item(ActivityLimits.planID)?.text == "5/5 · Report")
        #expect(buffer.item(ActivityLimits.planID)?.seq == 1)
    }

    @Test func codexTurnsAndErrorsBecomeStatusAndErrorItems() {
        var buffer = WorkerActivityBuffer()
        Fixture.codex(&buffer, Fixture.notify("turn/started", ["turn": ["id": "t1", "status": "inProgress"]]))
        Fixture.codex(&buffer, Fixture.notify("turn/completed", [
            "turn": ["id": "t1", "status": "failed", "error": ["message": "boom"]],
        ]))
        Fixture.codex(&buffer, Fixture.notify("turn/completed", ["turn": ["id": "t2", "status": "completed"]]))
        Fixture.codex(&buffer, Fixture.notify("error", [
            "error": ["message": "stream disconnected"], "willRetry": true, "turnId": "t3",
        ]))
        Fixture.codex(&buffer, ["id": 3, "error": ["code": -32600, "message": "unknown model"]])
        Fixture.codex(&buffer, [
            "id": 7, "method": "item/commandExecution/requestApproval", "params": ["command": "rm"],
        ])

        #expect(Fixture.ids(buffer.items)
            == ["turn:t1:started", "turn:t1:ended", "turn:t2:ended", "error-4", "error-5"])
        #expect(buffer.item("turn:t1:started")?.text == "Turn started")
        #expect(buffer.item("turn:t1:started")?.state == nil)
        #expect(buffer.item("turn:t1:ended")?.text == "Turn failed: boom")
        #expect(buffer.item("turn:t1:ended")?.state == .failed)
        #expect(buffer.item("turn:t2:ended")?.text == "Turn completed")
        #expect(buffer.item("turn:t2:ended")?.state == .done)
        #expect(buffer.item("error-4")?.kind == .error)
        #expect(buffer.item("error-4")?.text == "stream disconnected (retrying)")
        #expect(buffer.item("error-5")?.text == "unknown model")
        #expect(buffer.item("error-5")?.detail == "code -32600")
    }

    @Test func codexReasoningShowsItsSummaryAsItStreams() {
        var buffer = WorkerActivityBuffer()
        Fixture.codex(&buffer, Fixture.notify("item/started", [
            "item": ["type": "reasoning", "id": "rs_1", "summary": [], "content": []],
        ]))
        #expect(buffer.items.isEmpty)
        func delta(_ text: String) -> OrderedJSON {
            Fixture.notify("item/reasoning/summaryTextDelta", [
                "itemId": "rs_1", "delta": .string(text), "summaryIndex": 0,
            ])
        }
        Fixture.codex(&buffer, delta("Looking at"))
        Fixture.codex(&buffer, delta(" the parser"))
        Fixture.codex(&buffer, Fixture.notify("item/reasoning/summaryPartAdded", ["itemId": "rs_1", "summaryIndex": 1]))
        Fixture.codex(&buffer, delta("Then the tests"))
        #expect(buffer.item("rs_1")?.kind == .reasoning)
        #expect(buffer.item("rs_1")?.text == "Looking at the parser\n\nThen the tests")

        Fixture.codex(&buffer, Fixture.notify("item/completed", [
            "item": ["type": "reasoning", "id": "rs_1", "summary": ["Looking at the parser", "Then the tests"],
                     "content": []],
        ]))
        #expect(buffer.item("rs_1")?.text == "Looking at the parser\n\nThen the tests")
        #expect(buffer.items.count == 1)
    }

    @Test func aCodexMcpCallIsAToolItemWithItsResult() {
        var buffer = WorkerActivityBuffer()
        var call: OrderedJSONObject = [
            "type": "mcpToolCall", "id": "call-1", "server": "github", "tool": "search_issues",
            "status": "inProgress", "arguments": ["query": "crash"],
        ]
        Fixture.codex(&buffer, Fixture.notify("item/started", ["item": .object(call)]))
        #expect(buffer.item("call-1")?.kind == .tool)
        #expect(buffer.item("call-1")?.text == "github/search_issues")
        #expect(buffer.item("call-1")?.state == .running)

        Fixture.codex(&buffer, Fixture.notify("item/mcpToolCall/progress", ["itemId": "call-1", "message": "page 2"]))
        #expect(buffer.item("call-1")?.detail == "page 2")

        var completed = call
        completed["status"] = "completed"
        completed["result"] = ["content": [["type": "text", "text": "3 issues"]]]
        Fixture.codex(&buffer, Fixture.notify("item/completed", ["item": .object(completed)]))
        #expect(buffer.item("call-1")?.state == .done)
        #expect(buffer.item("call-1")?.detail == "3 issues")

        call["id"] = "call-2"
        call["status"] = "failed"
        call["error"] = ["message": "rate limited"]
        Fixture.codex(&buffer, Fixture.notify("item/completed", ["item": .object(call)]))
        #expect(buffer.item("call-2")?.state == .failed)
        #expect(buffer.item("call-2")?.detail == "rate limited")
    }
}
