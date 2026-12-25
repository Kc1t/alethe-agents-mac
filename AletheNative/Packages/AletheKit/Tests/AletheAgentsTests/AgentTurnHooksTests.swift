@testable import AletheAgents
import Foundation
import Synchronization
import Testing

@Suite struct AgentTurnHooksTests {
    private func event(_ json: String) -> AgentHookEvent? { AgentHookEvent.claude(Data(json.utf8)) }

    private func finished(_ tool: String) -> AgentHookEvent? {
        event(#"{"hook_event_name":"PostToolUse","tool_name":"\#(tool)"}"#)
    }

    @Test func aTurnThatFailsOrIsInterruptedIsOver() {
        let failed = event(#"{"hook_event_name":"StopFailure","last_assistant_message":"API Error"}"#)
        #expect(failed == AgentHookEvent(activity: .done, message: "API Error"))
        #expect(event(#"{"hook_event_name":"Interrupt","reason":"stop"}"#)?.activity == .done)
    }

    @Test func aToolThatRanEndsTheQuestionAboutIt() throws {
        let bash = try #require(finished("Bash"))
        #expect(bash.activity(after: .needsInput, asked: "Claude needs your permission to use Bash") == .working)
        #expect(bash.activity(after: .needsInput, asked: "Claude needs your permission") == .working)
        #expect(bash.activity(after: .needsInput, asked: "Claude needs your permission to use WebFetch") == nil)
        for state in [AgentActivity.idle, .working, .done] {
            #expect(bash.activity(after: state, asked: nil) == nil, "a late notice does not start a turn")
        }
        #expect(finished("Agent")?.activity(after: .needsInput, asked: "Claude needs your permission") == nil)
        let failed = event(#"{"hook_event_name":"PostToolUseFailure","tool_name":"Bash"}"#)
        #expect(failed?.activity(after: .needsInput, asked: nil) == .working)
        #expect(event(#"{"hook_event_name":"PostToolUse","tool_name":"Bash","agent_id":"a1"}"#) == nil)
        #expect(event(#"{"hook_event_name":"Stop"}"#)?.activity(after: .needsInput, asked: nil) == .done)
    }

    @Test func interruptIsOnlyAskedOfAVersionThatKnowsIt() throws {
        func names(_ reportsInterrupts: Bool) throws -> Set<String> {
            let data = AgentHookWiring.claudeSettings(endpoint: "http://127.0.0.1:1", token: "t", tab: "a",
                                                      reportsInterrupts: reportsInterrupts)
            let settings = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            return Set(try #require(settings["hooks"] as? [String: Any]).keys)
        }
        #expect(try !names(false).contains("Interrupt"))
        #expect(try names(true) == Set(AgentHookWiring.events + ["Interrupt"]))
    }

    @Test func onlyTheReportIsAllowedWithoutAskingThePerson() throws {
        func permissions(_ orchestrator: Bool) throws -> [String: [String]]? {
            let data = AgentHookWiring.claudeSettings(endpoint: "http://127.0.0.1:1", token: "t", tab: "a",
                                                      orchestrator: orchestrator)
            let settings = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            return settings["permissions"] as? [String: [String]]
        }
        #expect(try permissions(true) == ["allow": ["mcp__alethe__alethe_report"]])
        #expect(try permissions(false) == nil)
    }

    @Test func theVersionComesFromWhereClaudeIsInstalled() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "claude-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        func install(_ path: String, _ text: String = "") throws -> URL {
            let file = root.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
            return file
        }
        let program = try install("versions/bundles/2.1.356@abc/claude.app/Contents/MacOS/claude")
        let link = root.appending(path: "claude")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: program)
        #expect(ClaudeVersion.installed(at: link) == "2.1.356")
        #expect(ClaudeVersion.reportsInterrupts(link.path))
        #expect(ClaudeVersion.reportsInterrupts(try install("versions/2.1.335").path))
        #expect(!ClaudeVersion.reportsInterrupts(try install("versions/2.1.334").path))
        #expect(!ClaudeVersion.reportsInterrupts(try install("bin/claude").path))
        #expect(!ClaudeVersion.reportsInterrupts(nil))
        _ = try install("node/18.0.0/lib/@anthropic-ai/claude-code/package.json", #"{"version":"2.2.0"}"#)
        let packaged = try install("node/18.0.0/lib/@anthropic-ai/claude-code/cli.js")
        #expect(ClaudeVersion.installed(at: packaged) == "2.2.0")
    }

    @Test func aClosedConnectionEndsTheAnswer() async throws {
        let server = AgentHookServer(token: "secret") { _, _, _ in }
        let ends = Mutex<[String]>([])
        server.setMcpHandler { _, _ in
            do { try await Task.sleep(for: .seconds(2)) } catch { ends.withLock { $0.append("cancelled") } }
            return .accepted
        }
        let endpoint = try #require(await server.start())
        defer { server.stop() }
        var request = URLRequest(url: try #require(URL(string: "\(endpoint)/mcp")))
        request.httpMethod = "POST"
        request.setValue("secret", forHTTPHeaderField: "X-Alethe-Token")
        request.httpBody = Data("{}".utf8)
        let asking = Task { [request] in try await URLSession.shared.data(for: request) }
        try await Task.sleep(for: .milliseconds(200))
        #expect(ends.withLock { $0.isEmpty })
        asking.cancel()
        for _ in 0..<100 where ends.withLock({ $0.isEmpty }) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(ends.withLock { $0 } == ["cancelled"])
    }
}
