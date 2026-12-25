import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Synchronization
import Testing

final class FakeComputers: LinkedComputerCalls {
    struct Received {
        var computer: String
        var tool: String
        var arguments: OrderedJSONObject
    }

    let received = Mutex<[Received]>([])
    let busyAnswers = Mutex(0)
    let waitAnswers = Mutex<[OrderedJSON]>([])
    let extra = Mutex<OrderedJSONObject>([:])
    var thisComputer: (name: String, platform: String) { ("Desk", "macos") }

    func statuses() async -> [LinkedComputerStatus] {
        [LinkedComputerStatus(id: "l1", name: "Tower", platform: "windows", isOnline: true, allowsControl: true)]
    }

    func call(_ computer: String, tool: String, arguments: OrderedJSONObject) async throws -> LinkedComputerAnswer {
        received.withLock { $0.append(Received(computer: computer, tool: tool, arguments: arguments)) }
        if tool == "alethe_wait" {
            let answer = waitAnswers.withLock { $0.isEmpty ? nil : $0.removeFirst() }
            guard let answer else { throw OrchestratorToolError("offline") }
            return LinkedComputerAnswer(name: "Tower", reply: answer)
        }
        if tool == "alethe_open_terminal" { return LinkedComputerAnswer(name: "Tower", reply: ["terminalId": "far"]) }
        let busy = busyAnswers.withLock { left in
            defer { left = max(0, left - 1) }
            return left > 0
        }
        var terminal: OrderedJSONObject = ["activity": busy ? "working" : "done"]
        for member in extra.withLock({ $0 }) { terminal[member.key] = member.value }
        return LinkedComputerAnswer(name: "Tower", reply: ["terminal": .object(terminal)])
    }
}

@MainActor
@Suite struct WorkspaceComputersTests {
    private let host = FakeWorkspace.shop()
    private let computers = FakeComputers()

    private func call(_ name: String, _ arguments: OrderedJSONObject) async throws -> OrderedJSONObject {
        let control = WorkspaceControl(host: host, computers: computers)
        return try #require(await control.callTool(name: name, arguments: arguments, planner: "me").objectValue)
    }

    @Test func listsThisComputerAndTheLinkedOnes() async throws {
        let listed = try await call("alethe_computers", [:])["computers"]?.arrayValue?.compactMap(\.objectValue) ?? []
        #expect(listed.map { $0["name"]?.stringValue } == ["Desk", "Tower"])
        #expect(listed.first?["computer"] == "this")
        #expect(listed.last?["allowsControl"] == true)
    }

    @Test func aCallForAnotherComputerIsForwardedWithoutTheName() async throws {
        let reply = try await call("alethe_open_project", ["folder": "~/x", "computer": "tower"])
        #expect(reply["computer"] == "Tower")
        let sent = computers.received.withLock { $0 }
        #expect(sent.count == 1)
        #expect(sent.first?.computer == "tower")
        #expect(sent.first?.arguments.keys == ["folder"])
        #expect(host.list.count == 1)
    }

    @Test func namingThisComputerRunsHere() async throws {
        for name in ["this", "desk"] {
            #expect(try await call("alethe_terminals", ["computer": .string(name)])["projects"]?.arrayValue?.count == 1)
        }
        #expect(computers.received.withLock { $0.isEmpty })
    }

    @Test func waitingAsksAgainInShortCallsUntilTheAgentStops() async throws {
        computers.busyAnswers.withLock { $0 = 2 }
        _ = try await call("alethe_read_terminal", ["terminalId": "t", "wait": true, "computer": "l1"])
        let sent = computers.received.withLock { $0 }
        #expect(sent.count == 3)
        #expect(sent.allSatisfy { ($0.arguments["timeoutMs"]?.intValue ?? 0) <= 15_000 })
    }

    @Test func aLinkedComputerCannotRelayOrListComputers() async throws {
        let control = WorkspaceControl(host: host)
        let listed = try await control.callFromLinkedComputer("l1", tool: "alethe_terminals", arguments: [:])
        #expect(listed.objectValue?["projects"]?.arrayValue?.count == 1)
        await #expect(throws: OrchestratorToolError.self) {
            try await control.callFromLinkedComputer("l1", tool: "alethe_terminals", arguments: ["computer": "x"])
        }
        await #expect(throws: OrchestratorToolError.self) {
            try await control.callFromLinkedComputer("l1", tool: "alethe_computers", arguments: [:])
        }
        await #expect(throws: OrchestratorToolError.self) {
            try await control.callFromLinkedComputer("l1", tool: "alethe_delegate", arguments: [:])
        }
    }

    @Test func workOnAnotherComputerWakesThePlannerHere() async throws {
        let followed = FollowedAgents()
        let pace = WorkspaceControl.Pace(poll: .milliseconds(5), settle: .milliseconds(5), start: .milliseconds(20))
        let control = WorkspaceControl(host: host, computers: computers, followed: followed, pace: pace)
        computers.waitAnswers.withLock {
            $0 = [["news": [], "working": [["terminalId": "far"]]],
                  ["news": [["terminalId": "far", "outcome": "done", "project": "Api"]], "working": []]]
        }
        let opening: OrderedJSONObject = ["project": "Api", "message": "go", "computer": "tower"]
        _ = try await control.callTool(name: "alethe_open_terminal", arguments: opening, planner: "me")
        for _ in 0..<40 where host.notices.isEmpty {
            await control.refreshNews()
            await control.wakePlanners()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(host.notices.first?.contains("the agent in Api on Tower (far) is done") == true)
        let read = try await control.callTool(name: "alethe_wait", arguments: [:], planner: "me").objectValue
        #expect(read?["news"]?.arrayValue?.first?.objectValue?["computer"] == "Tower")
        #expect(followed.isEmpty)
        let asked = computers.received.withLock { $0.filter { $0.tool == "alethe_wait" } }
        #expect(asked.count == 2)
        #expect(asked.allSatisfy { $0.arguments["terminalIds"] == ["far"] })
    }

    @Test func anAnswerAboutAnOlderMessageIsNotNews() async throws {
        let followed = FollowedAgents()
        let control = WorkspaceControl(host: host, computers: computers, followed: followed)
        computers.waitAnswers.withLock {
            $0 = [["news": [["terminalId": "far", "outcome": "done", "project": "Api"]], "working": []]]
        }
        control.follow("far", on: "tower", for: "me", hasWorked: true)
        await control.refreshNews()
        control.follow("far", on: "tower", for: "me", hasWorked: true)
        for _ in 0..<20 where !followed.asking.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        #expect(followed.follows.count == 1)
        #expect(followed.follows.first?.news == nil)
    }

    @Test func anOldOutageDoesNotCountForLaterWork() async throws {
        let followed = FollowedAgents()
        let control = WorkspaceControl(host: host, computers: computers, followed: followed)
        let old = ContinuousClock.now - .seconds(700)
        for _ in 0..<5 { #expect(!followed.isOut("tower", failedAt: old, for: .seconds(600))) }
        await control.refreshNews()
        control.follow("far", on: "tower", for: "me", hasWorked: true)
        await control.refreshNews()
        for _ in 0..<20 where !followed.asking.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        #expect(followed.follows.first?.news == nil)
        #expect(followed.outages["tower"]?.failures == 1)
    }

    @Test func timeAsleepIsNotAnOutage() {
        let followed = FollowedAgents()
        let start = ContinuousClock.now
        let limit = Duration.seconds(600)
        for _ in 0..<3 { #expect(!followed.isOut("tower", failedAt: start, for: limit)) }
        #expect(!followed.isOut("tower", failedAt: start + .seconds(9_000), for: limit))
        #expect(followed.isOut("tower", failedAt: start + .seconds(9_030), for: limit))
        followed.answered("tower")
        #expect(!followed.isOut("tower", failedAt: start + .seconds(9_060), for: limit))
    }

    @Test func readingThereEndsTheFollowOnlyWhenTheTurnIsOver() async throws {
        let unfinished: [OrderedJSONObject] = [
            ["firstMessagePending": true], ["backgroundCommand": true], ["liveWorkers": 1], ["quietSeconds": 4],
            ["activity": "needs_input"],
        ]
        for (extra, isKept) in unfinished.map({ ($0, true) }) + [(["quietSeconds": 5], false), ([:], false)] {
            let followed = FollowedAgents()
            let control = WorkspaceControl(host: host, computers: computers, followed: followed)
            control.follow("far", on: "tower", for: "me", hasWorked: true)
            computers.extra.withLock { $0 = extra }
            let reading: OrderedJSONObject = ["terminalId": "far", "wait": true, "computer": "tower"]
            _ = try await control.callTool(name: "alethe_read_terminal", arguments: reading, planner: "me")
            #expect(followed.isEmpty != isKept, "\(extra)")
        }
    }

    @Test func aComputerThatRefusesSaysWhy() {
        var status = LinkedComputerStatus(id: "l1", name: "Tower", platform: "linux", isOnline: false)
        #expect(status.json.objectValue?["problem"] == nil)
        status.problem = "Tower: the clocks of the two computers are too far apart"
        #expect(status.json.objectValue?["online"] == false)
        #expect(status.json.objectValue?["problem"]?.stringValue?.contains("clocks") == true)
    }

    @Test func waitingForTheEndThereLeavesNothingToTell() async throws {
        let followed = FollowedAgents()
        let control = WorkspaceControl(host: host, computers: computers, followed: followed)
        let opening: OrderedJSONObject = ["project": "Api", "message": "go", "computer": "tower"]
        _ = try await control.callTool(name: "alethe_open_terminal", arguments: opening, planner: "me")
        #expect(followed.follows.count == 1)
        let reading: OrderedJSONObject = ["terminalId": "far", "wait": true, "computer": "tower"]
        _ = try await control.callTool(name: "alethe_read_terminal", arguments: reading, planner: "me")
        #expect(followed.isEmpty)
    }

    @Test func aLinkedComputerIsAnsweredAboutTheTerminalsItNames() async throws {
        let control = WorkspaceControl(host: host, pace: .init(poll: .milliseconds(5), settle: .milliseconds(5)))
        let arguments: OrderedJSONObject = ["terminalIds": ["me", "gone"], "timeoutMs": 500]
        let reply = try await control.callFromLinkedComputer("l1", tool: "alethe_wait", arguments: arguments)
        let news = reply.objectValue?["news"]?.arrayValue?.compactMap(\.objectValue) ?? []
        #expect(news.contains { $0["terminalId"] == "gone" && $0["outcome"] == "closed" })
        await #expect(throws: OrchestratorToolError.self) {
            try await control.callFromLinkedComputer("l1", tool: "alethe_wait", arguments: [:])
        }
        await #expect(throws: OrchestratorToolError.self) {
            let report: OrderedJSONObject = ["status": "done", "text": "x"]
            _ = try await control.callFromLinkedComputer("l1", tool: "alethe_report", arguments: report)
        }
    }
}
