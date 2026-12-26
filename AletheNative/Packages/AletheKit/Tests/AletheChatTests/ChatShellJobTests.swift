import AletheChat
import Darwin
import Foundation
import Testing

@Suite("Chat shell commands")
struct ChatShellJobTests {
    private static let shell = ChatProgram(executable: URL(filePath: "/bin/sh"),
                                           environment: ["PATH": "/usr/bin:/bin", "HOME": "/var/empty",
                                                         "ENV": "/dev/null"])

    private static func groupIsGone(_ leader: pid_t) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(3))
        while clock.now < deadline {
            if Darwin.kill(-leader, 0) == -1, errno == ESRCH { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    private static func folder() throws -> String {
        let url = FileManager.default.temporaryDirectory.appending(path: "alethe-shell-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path(percentEncoded: false)
    }

    @Test func aCommandRunsInTheFolderAndKeepsBothPipes() async throws {
        let folder = try Self.folder()
        let job = try ChatShellJob.start("pwd; echo oops >&2", in: folder, shell: Self.shell)
        let result = await job.result()
        #expect(result.exitCode == 0)
        #expect(result.output.contains("alethe-shell-"))
        #expect(result.output.contains("oops"))
        #expect(!result.truncated && !result.timedOut && !result.cancelled)
    }

    @Test func theExitCodeComesBack() async throws {
        let job = try ChatShellJob.start("printf before; exit 3", in: try Self.folder(), shell: Self.shell)
        let result = await job.result()
        #expect(result.exitCode == 3)
        #expect(result.output == "before")
    }

    @Test func aCommandThatRunsTooLongIsStopped() async throws {
        let clock = ContinuousClock()
        let started = clock.now
        let job = try ChatShellJob.start("echo start; sleep 30", in: try Self.folder(), shell: Self.shell,
                                         timeout: .seconds(1))
        let result = await job.result()
        #expect(result.timedOut)
        #expect(result.exitCode == nil)
        #expect(result.output == "start")
        #expect(clock.now - started < .seconds(10))
    }

    @Test func cancellingStopsTheCommandAndWhatItStarted() async throws {
        let job = try ChatShellJob.start("sleep 30 & wait", in: try Self.folder(), shell: Self.shell)
        try await Task.sleep(for: .milliseconds(200))
        job.cancel()
        let result = await job.result()
        #expect(result.cancelled)
        #expect(result.exitCode == nil)
        #expect(await Self.groupIsGone(job.pid))
    }

    @Test func theCommandRunsWithoutALoginProfile() async throws {
        let job = try ChatShellJob.start("shopt -q login_shell 2>/dev/null && echo login", in: try Self.folder(),
                                         shell: Self.shell)
        let result = await job.result()
        #expect(!result.output.contains("login"))
    }

    @Test func emptyAndOversizedCommandsAndMissingFoldersAreRefused() throws {
        let folder = try Self.folder()
        #expect(throws: ChatShellError.emptyCommand) { try ChatShellJob.start("  ", in: folder, shell: Self.shell) }
        #expect(throws: ChatShellError.commandTooLong) {
            try ChatShellJob.start(String(repeating: "a", count: 9_000), in: folder, shell: Self.shell)
        }
        #expect(throws: ChatShellError.directoryNotFound) {
            try ChatShellJob.start("ls", in: folder + "/missing", shell: Self.shell)
        }
    }
}
