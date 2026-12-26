import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private actor Exits {
    private(set) var codes: [Int32?] = []

    func add(_ code: Int32?) {
        codes.append(code)
    }

    func firstCode(within limit: Duration) async -> Int32?? {
        let deadline = ContinuousClock.now + limit
        while codes.isEmpty, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        return codes.first
    }
}

private func folder() throws -> String {
    let url = FileManager.default.temporaryDirectory.appending(path: "alethe-shell-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url.path(percentEncoded: false)
}

private func launch(_ host: ProcessShellHost, _ command: String, in cwd: String, exits: Exits) async throws {
    try await host.open("shell-01", run: 1, command: command, cwd: cwd) { code in
        Task { await exits.add(code) }
    }
}

@Suite(.timeLimit(.minutes(1))) struct ProcessShellHostTests {
    @Test func aCommandRunsInItsFolderWithErrorsInTheOutputAndReportsItsExitCode() async throws {
        let cwd = try folder()
        defer { try? FileManager.default.removeItem(atPath: cwd) }
        let host = ProcessShellHost(shell: "/bin/sh")
        let exits = Exits()
        try await launch(host, "pwd; echo broken >&2; exit 3", in: cwd, exits: exits)
        let code = await exits.firstCode(within: .seconds(10))
        #expect(code == 3, "\(String(describing: code))")
        let printed = await host.output("shell-01", maxBytes: OrchestratorShells.outputBytes)
        #expect(printed.contains("alethe-shell-"), "\(printed)")
        #expect(printed.contains("broken"), "errors reach the output too: \(printed)")
    }

    @Test func stoppingEndsARunningCommandWithCtrlC() async throws {
        let cwd = try folder()
        defer { try? FileManager.default.removeItem(atPath: cwd) }
        let host = ProcessShellHost(shell: "/bin/sh", grace: .seconds(5))
        let exits = Exits()
        try await launch(host, "echo started; sleep 60", in: cwd, exits: exits)
        try await Task.sleep(for: .milliseconds(300))
        let started = ContinuousClock.now
        try await host.stop("shell-01")
        #expect(ContinuousClock.now - started < .seconds(4), "Ctrl+C ends sleep without waiting out the grace")
        #expect(await exits.firstCode(within: .seconds(5)) != nil)
    }

    @Test func aCommandThatIgnoresCtrlCIsKilledAfterTheGrace() async throws {
        let cwd = try folder()
        defer { try? FileManager.default.removeItem(atPath: cwd) }
        let host = ProcessShellHost(shell: "/bin/sh", grace: .milliseconds(500))
        let exits = Exits()
        try await launch(host, "trap '' INT; sleep 60", in: cwd, exits: exits)
        try await Task.sleep(for: .milliseconds(300))
        let started = ContinuousClock.now
        try await host.stop("shell-01")
        #expect(ContinuousClock.now - started < .seconds(4))
        #expect(await exits.firstCode(within: .seconds(5)) != nil, "the process tree is gone")
    }

    @Test func aMissingFolderIsRefused() async throws {
        let host = ProcessShellHost(shell: "/bin/sh")
        await #expect(throws: OrchestratorToolError("the folder /no/such/folder does not exist")) {
            try await host.open("shell-01", run: 1, command: "true", cwd: "/no/such/folder") { _ in }
        }
    }
}
