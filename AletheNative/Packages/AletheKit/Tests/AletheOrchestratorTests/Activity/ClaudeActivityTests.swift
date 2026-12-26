import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

@Suite struct ClaudeActivityTests {
    private typealias Fixture = ActivityFixture

    private func toolUse(_ id: String, _ name: String, _ input: OrderedJSON) -> OrderedJSON {
        ["type": "tool_use", "id": .string(id), "name": .string(name), "input": input]
    }

    @Test func claudeToolCallsRunUntilTheirResultsComeBack() {
        var buffer = WorkerActivityBuffer()
        Fixture.claude(&buffer, Fixture.assistant("u1", ["type": "thinking", "thinking": "", "signature": "s"]))
        Fixture.claude(&buffer, Fixture.assistant("u2", ["type": "text", "text": "Running it now."]))
        Fixture.claude(&buffer, Fixture.assistant("u3", toolUse("toolu_1", "Bash", [
            "command": "echo hello-activity", "description": "Print",
        ])))
        #expect(buffer.item("toolu_1")?.state == .running)
        Fixture.claude(&buffer, Fixture.toolResult("toolu_1", "hello-activity", isError: false))
        Fixture.claude(&buffer, Fixture.assistant("u4", toolUse("toolu_2", "Read", [
            "file_path": #"D:\work\app\notes.txt"#,
        ])))
        Fixture.claude(&buffer, Fixture.toolResult("toolu_2", "1\tline one\n2\tline two\n3\t"))
        Fixture.claude(&buffer, Fixture.assistant("u5", toolUse("toolu_3", "Bash", ["command": "exit 3"])))
        Fixture.claude(&buffer, Fixture.toolResult("toolu_3", "Exit code 3", isError: true))
        Fixture.claude(&buffer, Fixture.assistant("u6", toolUse("toolu_4", "Edit", [
            "file_path": #"D:\work\app\src\main.rs"#, "old_string": "a", "new_string": "b",
        ])))
        Fixture.claude(&buffer, Fixture.toolResult("toolu_4", [["type": "text", "text": "The file was updated."]]))

        #expect(Fixture.ids(buffer.items) == ["u2:text:0", "toolu_1", "toolu_2", "toolu_3", "toolu_4"])
        #expect(buffer.item("u2:text:0")?.kind == .message)
        #expect(buffer.item("u2:text:0")?.text == "Running it now.")

        let echo = buffer.item("toolu_1")
        #expect(echo?.kind == .command && echo?.text == "echo hello-activity")
        #expect(echo?.state == .done && echo?.exitCode == nil && echo?.detail == "hello-activity")

        let read = buffer.item("toolu_2")
        #expect(read?.kind == .tool && read?.text == "Read notes.txt" && read?.state == .done)
        #expect(read?.detail == "1\tline one\n2\tline two\n3")

        let exit = buffer.item("toolu_3")
        #expect(exit?.state == .failed && exit?.exitCode == 3 && exit?.detail == "Exit code 3")

        let edit = buffer.item("toolu_4")
        #expect(edit?.kind == .file && edit?.text == #"src\main.rs"#)
        #expect(edit?.state == .done && edit?.detail == "The file was updated.")
    }

    @Test func claudeTodosAndSubagentToolsMapToTheirKinds() {
        var buffer = WorkerActivityBuffer()
        Fixture.claude(&buffer, Fixture.assistant("u1", toolUse("toolu_t", "TodoWrite", [
            "todos": [
                ["content": "Read", "status": "completed", "activeForm": "Reading"],
                ["content": "Fix", "status": "in_progress", "activeForm": "Fixing"],
                ["content": "Test", "status": "pending", "activeForm": "Testing"],
            ],
        ])))
        Fixture.claude(&buffer, Fixture.toolResult("toolu_t", "Todos have been modified"))
        #expect(Fixture.ids(buffer.items) == [ActivityLimits.planID])
        #expect(buffer.item(ActivityLimits.planID)?.text == "1/3 · Fix")
        #expect(buffer.item(ActivityLimits.planID)?.detail == "✓ Read\n• Fix\n• Test")

        let chatter: OrderedJSON = ["type": "text", "text": "subagent chatter"]
        Fixture.claude(&buffer, Fixture.assistant("u2", parent: "toolu_agent", chatter))
        Fixture.claude(&buffer, Fixture.assistant("u3", parent: "toolu_agent", toolUse("toolu_sub", "Grep", [
            "pattern": "fn main", "path": #"D:\work\app\src"#,
        ])))
        #expect(buffer.item("toolu_sub")?.text == "Grep fn main in src")
        #expect(Fixture.ids(buffer.items) == [ActivityLimits.planID, "toolu_sub"])
    }

    @Test func claudeDenialsAndResultsMapToErrorAndStatusItems() {
        var buffer = WorkerActivityBuffer()
        Fixture.claude(&buffer, [
            "type": "system", "subtype": "permission_denied", "tool_name": "Bash", "tool_use_id": "toolu_x",
            "message": "Permission to use Bash has been denied.",
        ])
        Fixture.claude(&buffer, [
            "type": "result", "subtype": "success", "is_error": false, "num_turns": 4,
            "total_cost_usd": .number("0.0315464"), "result": "done", "terminal_reason": "completed", "uuid": "r1",
        ])
        Fixture.claude(&buffer, [
            "type": "result", "subtype": "error_max_turns", "is_error": true, "num_turns": 1,
            "terminal_reason": "max_turns", "uuid": "r2",
        ])
        Fixture.claude(&buffer, [
            "type": "result", "subtype": "error_during_execution", "is_error": true,
            "terminal_reason": "aborted_streaming", "uuid": "r3",
        ])

        #expect(Fixture.ids(buffer.items) == ["error-1", "result:r1", "result:r2", "result:r3"])
        #expect(buffer.item("error-1")?.kind == .error)
        #expect(buffer.item("error-1")?.text == "Permission to use Bash has been denied.")
        #expect(buffer.item("result:r1")?.text == "Completed · 4 turns · $0.03")
        #expect(buffer.item("result:r1")?.state == .done)
        #expect(buffer.item("result:r2")?.text == "Failed: max turns · 1 turn")
        #expect(buffer.item("result:r2")?.state == .failed)
        #expect(buffer.item("result:r3")?.text == "Interrupted")
    }

    @Test func otherClaudeToolsReadAsTheirMostTellingInput() {
        let expected = [
            "mcp__github__search_issues": "github/search_issues", "WebSearch": "WebSearch swift actors",
            "Task": "Agent Explore the parser", "Skill": "Skill pdf", "": "Tool",
        ]
        let inputs: [String: OrderedJSON] = [
            "mcp__github__search_issues": ["query": "crash"], "WebSearch": ["query": "swift actors"],
            "Task": ["description": "Explore the parser"], "Skill": ["skill": "pdf"], "": [:],
        ]
        for (name, text) in expected {
            let shown = ClaudeTool(name: name, input: inputs[name] ?? .null, cwd: Fixture.cwd).shown
            #expect(shown.kind == .tool && shown.text == text, "\(name)")
        }
    }
}
