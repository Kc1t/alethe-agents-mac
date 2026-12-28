import Darwin
import Foundation

final class CommitSuggestProcess: @unchecked Sendable {
    let pid: pid_t
    private let output: FileHandle
    private let lock = NSLock()
    private var exitCode: Int32?
    private var printed: String?

    private init(pid: pid_t, output: FileHandle) {
        self.pid = pid
        self.output = output
    }

    static func spawn(program: URL, arguments: [String], input: URL, directory: URL,
                      environment: [String: String]) -> CommitSuggestProcess? {
        var fds: [Int32] = [0, 0]
        guard pipe(&fds) == 0 else { return nil }
        let (readEnd, writeEnd) = (fds[0], fds[1])
        _ = fcntl(readEnd, F_SETFD, FD_CLOEXEC)
        _ = fcntl(writeEnd, F_SETFD, FD_CLOEXEC)
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, input.path(percentEncoded: false), O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, writeEnd, 1)
        posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addchdir(&actions, directory.path(percentEncoded: false))
        let path = program.path(percentEncoded: false)
        let argv = [path] + arguments
        let envp = environment.map { "\($0.key)=\($0.value)" }
        var pid: pid_t = 0
        let result = withGroupAttributes { attributes in
            withCStrings(argv) { cArgv in
                withCStrings(envp) { cEnvp in posix_spawn(&pid, path, &actions, &attributes, cArgv, cEnvp) }
            }
        }
        close(writeEnd)
        guard result == 0 else {
            close(readEnd)
            return nil
        }
        let process = CommitSuggestProcess(pid: pid, output: FileHandle(fileDescriptor: readEnd, closeOnDealloc: true))
        process.startReading()
        return process
    }

    var finishedOutput: String? {
        lock.lock()
        defer { lock.unlock() }
        return printed
    }

    func exitStatus() -> Int32? {
        lock.lock()
        defer { lock.unlock() }
        guard exitCode == nil else { return exitCode }
        var raw: Int32 = 0
        let reaped = waitpid(pid, &raw, WNOHANG)
        if reaped == pid { exitCode = Self.code(raw) }
        if reaped < 0 { exitCode = -1 }
        return exitCode
    }

    func stopGroup(grace: Duration) {
        Darwin.kill(-pid, SIGTERM)
        Task.detached { [self] in
            try? await Task.sleep(for: grace)
            Darwin.kill(-pid, SIGKILL)
            reap()
        }
    }

    private func startReading() {
        let handle = output
        Thread.detachNewThread { [self] in
            store(String(bytes: handle.readDataToEndOfFile(), encoding: .utf8) ?? "")
        }
    }

    private func store(_ text: String) {
        lock.lock()
        defer { lock.unlock() }
        printed = text
    }

    private func reap() {
        lock.lock()
        defer { lock.unlock() }
        guard exitCode == nil else { return }
        var raw: Int32 = 0
        exitCode = waitpid(pid, &raw, 0) == pid ? Self.code(raw) : -1
    }

    private static func code(_ raw: Int32) -> Int32 {
        (raw & 0x7f) == 0 ? (raw >> 8) & 0xff : -1
    }

    private static func withGroupAttributes(_ body: (inout posix_spawnattr_t?) -> Int32) -> Int32 {
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setpgroup(&attributes, 0)
        var noSignals = sigset_t()
        sigemptyset(&noSignals)
        posix_spawnattr_setsigmask(&attributes, &noSignals)
        var allSignals = sigset_t()
        sigfillset(&allSignals)
        posix_spawnattr_setsigdefault(&attributes, &allSignals)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK
                                                    | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT))
        return body(&attributes)
    }

    private static func withCStrings<R>(_ strings: [String], _ body: ([UnsafeMutablePointer<CChar>?]) -> R) -> R {
        let pointers = strings.map { strdup($0) } + [nil]
        defer { pointers.forEach { free($0) } }
        return body(pointers)
    }
}
