@testable import AletheTerminal
import Darwin
import Foundation
import Testing

@Suite(.timeLimit(.minutes(1))) struct PTYTreeTeardownTests {
    private static let script = "trap '' HUP; set -m; (trap '' HUP; exec sleep 600) & "
        + "echo \"child=$!\"; echo ready; while :; do sleep 1; done"
    private static let patience: Duration = .seconds(10)
    private static let settle: Duration = .seconds(5)

    @Test func terminateEndsEveryProcessEvenWhenTheTerminalIsReleasedAtOnce() async throws {
        var process: PTYProcess? = try PTYProcess(PTYLaunch(
            executable: "/bin/sh",
            arguments: ["sh", "-c", Self.script],
            environment: ["PATH": "/usr/bin:/bin"],
            workingDirectory: nil,
            size: PTYSize(columns: 80, rows: 24)
        ))
        let root = process?.pid ?? 0
        let child = await Self.childPID(of: process)
        #expect(root > 0)
        #expect(child > 0)
        process?.terminate(grace: .milliseconds(300))
        process = nil
        let leftovers = await Self.leftovers(of: [root, child])
        #expect(leftovers.isEmpty)
        for pid in leftovers { kill(pid, SIGKILL) }
    }

    @Test func quittingEndsTreesThatIgnoreTheHangupWithinTheLimit() async throws {
        let process = try PTYProcess(PTYLaunch(
            executable: "/bin/sh",
            arguments: ["sh", "-c", Self.script],
            environment: ["PATH": "/usr/bin:/bin"],
            workingDirectory: nil,
            size: PTYSize(columns: 80, rows: 24)
        ))
        let child = await Self.childPID(of: process)
        let teardown = try #require(process.terminate(grace: .seconds(30)))
        let clock = ContinuousClock()
        let started = clock.now
        await ProcessTreeTeardown.finish([teardown], grace: .milliseconds(200), limit: .seconds(3))
        #expect(clock.now - started < .seconds(2))
        #expect(teardown.survivors.isEmpty)
        #expect(child > 0)
        let leftovers = await Self.leftovers(of: [child])
        #expect(leftovers.isEmpty)
        for pid in leftovers { kill(pid, SIGKILL) }
    }

    private static func childPID(of process: PTYProcess?) async -> pid_t {
        let output = SharedOutput()
        return await withCheckedContinuation { continuation in
            let answer = AnswerOnce(continuation)
            process?.onOutput = { chunk in
                guard let pid = output.childPID(after: chunk) else { return }
                answer.resume(pid)
            }
            process?.start()
            Task {
                try? await Task.sleep(for: patience)
                answer.resume(0)
            }
        }
    }

    private static func leftovers(of pids: [pid_t]) async -> [pid_t] {
        let clock = ContinuousClock()
        let deadline = clock.now + settle
        var running = pids.filter(isRunning)
        while !running.isEmpty, clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(100))
            running = running.filter(isRunning)
        }
        return running
    }

    private static func isRunning(_ pid: pid_t) -> Bool {
        pid > 0 && kill(pid, 0) == 0
    }
}

private final class SharedOutput: @unchecked Sendable {
    private let lock = NSLock()
    private var text = ""

    func childPID(after chunk: Data) -> pid_t? {
        lock.withLock {
            text += String(bytes: chunk, encoding: .utf8) ?? ""
            guard text.contains("ready"),
                  let line = text.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix("child=") })
            else { return nil }
            return pid_t(line.dropFirst("child=".count).trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

private final class AnswerOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<pid_t, Never>?

    init(_ continuation: CheckedContinuation<pid_t, Never>) {
        self.continuation = continuation
    }

    func resume(_ pid: pid_t) {
        let waiting = lock.withLock {
            let waiting = continuation
            continuation = nil
            return waiting
        }
        waiting?.resume(returning: pid)
    }
}
