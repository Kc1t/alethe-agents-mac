import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Synchronization
import Testing

@MainActor
@Suite struct WorkspaceWaitingTests {
    private let host = FakeWorkspace([
        ControlledProject(id: "p1", name: "Shop", folder: "/code/shop", terminals: [.idle("me")]),
        ControlledProject(id: "p2", name: "Site", folder: "/code/site", terminals: [.idle("a"), .idle("b")]),
    ])
    private let followed = FollowedAgents()

    private var control: WorkspaceControl {
        let pace = WorkspaceControl.Pace(poll: .milliseconds(5), settle: .milliseconds(20), start: .milliseconds(40))
        return WorkspaceControl(host: host, followed: followed, pace: pace)
    }

    private func call(_ name: String, _ arguments: OrderedJSONObject = [:]) async throws -> OrderedJSONObject {
        try #require(await control.callTool(name: name, arguments: arguments, planner: "me").objectValue)
    }

    private func outcomes(_ reply: OrderedJSONObject) -> [String?] {
        reply["news"]?.arrayValue?.map { $0.objectValue?["outcome"]?.stringValue } ?? []
    }

    private func follow(_ id: String) { control.follow(id, for: "me", hasWorked: true) }

    @Test func aScreenThatStillChangesMeansTheTurnGoesOn() async throws {
        follow("a")
        host.change("a") { $0.quietSeconds = 1 }
        #expect(outcomes(try await call("alethe_wait", ["timeoutMs": 60])).isEmpty)
        host.change("a") { $0.quietSeconds = 5 }
        #expect(outcomes(try await call("alethe_wait", ["timeoutMs": 2000])) == ["turn_over"])
    }

    @Test func aTurnIsOverAfterTenMinutesEvenIfTheScreenChanges() {
        host.change("a") { $0.quietSeconds = 0 }
        var calm: ContinuousClock.Instant? = .now - .seconds(599)
        #expect(control.settled("a", calmSince: &calm) == nil)
        calm = .now - .seconds(600)
        #expect(control.settled("a", calmSince: &calm) == .turnOver)
    }

    @Test func aReportDoesNotWaitForTheScreen() async throws {
        follow("a")
        host.change("a") { $0.quietSeconds = 0 }
        followed.write(AgentReport(status: .done, text: "Fixed."), for: "a")
        #expect(outcomes(try await call("alethe_wait", ["timeoutMs": 2000])) == ["done"])
    }

    @Test func readingWhileTheScreenChangesKeepsTheFollow() async throws {
        follow("a")
        host.change("a") { $0.quietSeconds = 1 }
        let reading: OrderedJSONObject = ["terminalId": "a", "wait": true, "timeoutMs": 60]
        let terminal = try await call("alethe_read_terminal", reading)["terminal"]?.objectValue
        #expect(terminal?["backgroundCommand"] == nil)
        #expect(followed.follows.count == 1)
        host.change("a") { $0.quietSeconds = 5; $0.runsBackgroundCommand = true }
        #expect(try await call("alethe_read_terminal", reading)["terminal"]?.objectValue?["backgroundCommand"] == true)
        #expect(followed.follows.count == 1)
    }

    @Test func aQuestionOnScreenKeepsTheFollowOfAReader() async throws {
        follow("a")
        host.change("a") { $0.activity = .needsInput; $0.quietSeconds = 0 }
        _ = try await call("alethe_read_terminal", ["terminalId": "a", "wait": true, "timeoutMs": 60])
        #expect(followed.follows.first?.isWaitingForPerson == true)
    }

    @Test func aFollowStartedDuringAReadIsKept() async throws {
        follow("a")
        let first = followed.follows.first?.number
        host.change("a") { $0.activity = .working }
        let asked: OrderedJSONObject = ["terminalId": "a", "wait": true, "timeoutMs": 2000]
        let reading = Task { try await call("alethe_read_terminal", asked) }
        try await Task.sleep(for: .milliseconds(20))
        follow("a")
        host.change("a") { $0.activity = .done }
        _ = try await reading.value
        #expect(followed.follows.count == 1)
        #expect(followed.follows.first?.number != first)
    }

    @Test func aCancelledWaitLeavesTheNews() async throws {
        follow("a")
        host.change("a") { $0.activity = .working }
        let waiting = Task { try await call("alethe_wait", ["timeoutMs": 5000]) }
        try await Task.sleep(for: .milliseconds(20))
        host.change("a") { $0.activity = .done }
        waiting.cancel()
        let error = await #expect(throws: OrchestratorToolError.self) { _ = try await waiting.value }
        #expect(error?.description == "that call was cancelled")
        #expect(outcomes(try await call("alethe_wait", ["timeoutMs": 2000])) == ["turn_over"])
    }

    @Test func aQuestionIsToldWhileTheScreenBlinks() async throws {
        follow("a")
        host.change("a") { $0.activity = .needsInput; $0.quietSeconds = 0 }
        #expect(outcomes(try await call("alethe_wait", ["timeoutMs": 2000])) == ["needs_person"])
    }

    @Test func anAgentThatWaitsForThePersonDoesNotHideTheEndOfAnother() async throws {
        host.change("a") { $0.activity = .needsInput }
        let asked: OrderedJSONObject = ["terminalIds": ["a", "b"], "timeoutMs": 5000]
        let reply = try await control.callFromLinkedComputer("l1", tool: "alethe_wait", arguments: asked)
        #expect(outcomes(try #require(reply.objectValue)) == ["needs_person", "turn_over"])
    }

    @Test func aTerminalBeingPreparedIsRunning() {
        #expect(ControlledTerminal.State.shown(nil, isPreparing: true, isHibernated: false) == .running)
        #expect(ControlledTerminal.State.shown(.exited, isPreparing: true, isHibernated: false) == .running)
        #expect(ControlledTerminal.State.shown(.exited, isPreparing: false, isHibernated: true) == .exited)
        #expect(ControlledTerminal.State.shown(nil, isPreparing: false, isHibernated: true) == .suspended)
        #expect(ControlledTerminal.State.shown(nil, isPreparing: false, isHibernated: false) == .stopped)
    }
}

@Suite struct WaitingCallsTests {
    private let calls = WaitingCalls()

    private func body(_ tool: String, id: String = "7", arguments: String = "{}") -> Data {
        let params = #"{"name":"\#(tool)","arguments":\#(arguments)}"#
        return Data(#"{"jsonrpc":"2.0","id":\#(id),"method":"tools/call","params":\#(params)}"#.utf8)
    }

    private func start(
        _ body: Data, planner: String = "me", for time: Duration = .seconds(20)
    ) -> Task<String?, Never> {
        Task { [calls] in
            await calls.answer(body, planner: planner) {
                do { try await Task.sleep(for: time) } catch { return "cancelled" }
                return "finished"
            }
        }
    }

    private func cancel(_ id: String, planner: String = "me") async {
        let body = Data(#"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":\#(id)}}"#.utf8)
        _ = await calls.answer(body, planner: planner) { nil }
    }

    @Test func theAgentThatAskedCanCancelItsWait() async throws {
        let waits = start(body("alethe_wait"))
        let other = start(body("alethe_wait"), planner: "other", for: .seconds(1))
        let reads = start(body("alethe_read_terminal", id: #""r""#, arguments: #"{"wait":true}"#))
        try await Task.sleep(for: .milliseconds(50))
        await cancel("8")
        await cancel("7")
        await cancel(#""r""#)
        #expect(await waits.value == "cancelled")
        #expect(await reads.value == "cancelled")
        #expect(await other.value == "finished")
    }

    @Test func aClosedConnectionEndsAWaitButNotAChange() async throws {
        let waits = start(body("alethe_wait"))
        let sends = start(body("alethe_prompt_terminal"), for: .milliseconds(500))
        try await Task.sleep(for: .milliseconds(50))
        waits.cancel()
        sends.cancel()
        #expect(await waits.value == "cancelled")
        #expect(await sends.value == "finished")
    }

    @Test func anIdUsedAgainIsNotCancelledByTheOldNotice() async throws {
        await cancel("7")
        #expect(await start(body("alethe_wait"), for: .milliseconds(10)).value == "finished")
    }
}
