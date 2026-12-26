import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

@Suite struct ActivityHubTests {
    private typealias Fixture = ActivityFixture

    @Test func theHubHandsEachJobItsOwnChangesAndItsFullBuffer() throws {
        var hub = WorkerActivityHub()
        let started = Fixture.notify("turn/started", ["turn": ["id": "t1"]])
        let woke = hub.record("job-01", cwd: Fixture.cwd, claude: false, message: started, now: 5)
        #expect(woke)
        hub.record("job-02", cwd: Fixture.cwd, claude: true, message: Fixture.assistant("u1", [
            "type": "tool_use", "id": "toolu_1", "name": "Bash", "input": ["command": "ls x"],
        ]), now: 6)
        let failed = Fixture.toolResult("toolu_1", "Exit code 2\nls: x: No such file", isError: true)
        let wokeAgain = hub.record("job-02", cwd: Fixture.cwd, claude: true, message: failed, now: 7)
        #expect(!wokeAgain)

        let updates = hub.drain()
        #expect(updates.map(\.jobID) == ["job-01", "job-02"])
        #expect(updates.map(\.items.count) == [1, 1])
        #expect(hub.drain().isEmpty)

        let status = hub.snapshot("job-01").json
        #expect(status.member("jobId") == "job-01")
        let first = try #require(status.member("items")?.arrayValue?.first?.objectValue)
        #expect(first.keys == ["id", "seq", "at", "kind", "text"])
        #expect(first["kind"] == "status")

        let command = try #require(hub.snapshot("job-02").json.member("items")?.arrayValue?.first)
        #expect(command.member("kind") == "command")
        #expect(command.member("state") == "failed")
        #expect(command.member("exitCode") == 2)
        #expect(command.member("detail") == "Exit code 2\nls: x: No such file")
        #expect(command.member("at")?.uint64Value == 7)

        #expect(hub.snapshot("job-99").json == ["jobId": "job-99", "items": []])
    }

    @Test func theHubForgetsTheLeastRecentlyActiveJobPastItsLimit() {
        var hub = WorkerActivityHub()
        let started = Fixture.notify("turn/started", ["turn": ["id": "t"]])
        for number in 0...ActivityLimits.maxJobs {
            hub.record(String(format: "job-%02d", number), cwd: Fixture.cwd, claude: false, message: started, now: 1)
        }
        #expect(hub.jobs.count == ActivityLimits.maxJobs)
        #expect(hub.jobs["job-00"] == nil)
        #expect(hub.jobs[String(format: "job-%02d", ActivityLimits.maxJobs)] != nil)
        #expect(!hub.pending.contains("job-00"))

        hub.record("job-00", cwd: Fixture.cwd, claude: false,
                   message: Fixture.notify("error", ["error": ["message": "back again"]]), now: 2)
        let revived = hub.snapshot("job-00").items.first
        #expect(revived?.id == "error-2" && revived?.seq == 2)
    }

    @Test func aForgottenJobLeavesNothingBehind() {
        var hub = WorkerActivityHub()
        let started = Fixture.notify("turn/started", ["turn": ["id": "t"]])
        hub.record("job-01", cwd: Fixture.cwd, claude: false, message: started, now: 1)
        hub.forget(["job-01", "job-02"])
        #expect(hub.jobs.isEmpty && hub.retired.isEmpty && hub.pending.isEmpty)
        #expect(hub.snapshot("job-01").items.isEmpty)
    }
}
