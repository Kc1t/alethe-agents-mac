import AletheIntegrations
@testable import AletheOrchestrator
import Testing

@MainActor
@Suite struct AgentLinkTests {
    private let host = FakeWorkspace([
        ControlledProject(id: "p1", name: "Shop", folder: "/code/shop", terminals: [.idle("me")]),
        ControlledProject(id: "p2", name: "Site", folder: "/code/site", terminals: [.idle("a"), .idle("b")]),
    ])
    private let followed = FollowedAgents()

    private var control: WorkspaceControl {
        let pace = WorkspaceControl.Pace(poll: .milliseconds(5), settle: .milliseconds(20), start: .milliseconds(40))
        return WorkspaceControl(host: host, followed: followed, pace: pace)
    }

    private var agents: [String] { followed.links.map(\.agent) }

    private func call(_ name: String, _ arguments: OrderedJSONObject, by caller: String = "me") async throws {
        _ = try await control.callTool(name: name, arguments: arguments, planner: caller)
    }

    private func prompt(_ id: String, by caller: String = "me") async throws {
        try await call("alethe_prompt_terminal", ["terminalId": .string(id), "message": "go"], by: caller)
    }

    private func end(_ id: String) async throws {
        host.change(id) { $0.activity = .done }
        for _ in 0..<8 {
            await control.refreshNews()
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func aLinkRemembersHowTheAgentEndedAfterThePlannerReadIt() async throws {
        try await prompt("a")
        #expect(followed.links == [AgentLink(planner: "me", agent: "a")])
        try await end("a")
        #expect(followed.links.first?.outcome == .turnOver)
        try await call("alethe_wait", [:])
        #expect(followed.isEmpty)
        #expect(followed.links.first?.outcome == .turnOver)
        try await prompt("a")
        #expect(followed.links == [AgentLink(planner: "me", agent: "a")])
    }

    @Test func agentsOfTheSameRoundStayTogether() async throws {
        try await prompt("a")
        try await end("a")
        try await prompt("b")
        #expect(agents == ["a", "b"])
    }

    @Test func aNewRoundLeavesTheFinishedOnesBehind() async throws {
        try await prompt("a")
        try await end("a")
        try await call("alethe_wait", [:])
        try await prompt("b")
        #expect(agents == ["b"])
    }

    @Test func anAgentThatAskedStaysUntilItIsAnswered() async throws {
        try await prompt("a")
        try await call("alethe_report", ["status": "question", "text": "Which port?"], by: "a")
        try await end("a")
        try await call("alethe_wait", [:])
        #expect(followed.links.first?.outcome == .question)
        try await prompt("b")
        #expect(agents == ["a", "b"])
    }

    @Test func aSuspendedAgentLeaves() async throws {
        try await prompt("a")
        try await end("a")
        try await call("alethe_wait", [:])
        try await call("alethe_suspend_terminals", ["terminalIds": ["a"]])
        #expect(followed.links.isEmpty)
    }

    @Test func whatALinkedComputerStartsHereIsShownToo() async throws {
        let caller = WorkspaceControl.linkedCaller("tower")
        try await prompt("a", by: caller)
        try await prompt("b", by: caller)
        #expect(agents == ["a", "b"])
        #expect(followed.links.first?.linkedComputer == "tower")
        #expect(followed.isEmpty)
    }

    @Test func aPlannerThatIsGoneTakesItsLinksAlong() async throws {
        try await prompt("a")
        host.list[0].terminals = []
        try await end("a")
        await control.wakePlanners()
        #expect(followed.links.isEmpty)
    }
}
