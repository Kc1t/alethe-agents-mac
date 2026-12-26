import Darwin
import Foundation
import Synchronization

public struct ChatShellResult: Hashable, Sendable {
    public var exitCode: Int?
    public var output: String
    public var truncated: Bool
    public var timedOut: Bool
    public var cancelled: Bool
    public var durationMs: Double

    public init(exitCode: Int?, output: String, truncated: Bool = false, timedOut: Bool = false,
                cancelled: Bool = false, durationMs: Double = 0) {
        self.exitCode = exitCode
        self.output = output
        self.truncated = truncated
        self.timedOut = timedOut
        self.cancelled = cancelled
        self.durationMs = durationMs
    }
}

public struct ChatShellError: Error, Hashable, Sendable, CustomStringConvertible {
    public static let emptyCommand = ChatShellError("empty_command")
    public static let commandTooLong = ChatShellError("command_too_long")
    public static let directoryNotFound = ChatShellError("directory_not_found")

    public let description: String

    init(_ description: String) {
        self.description = description
    }
}

public enum ChatShellStop: Hashable, Sendable {
    case cancelled
    case timedOut
}

public final class ChatShellJob: Sendable {
    public static let timeout: Duration = .seconds(120)
    static let commandLimit = 8 * 1_024
    private static let readerGrace: Duration = .seconds(1)
    private static let graceStep: TimeInterval = 0.01
    private static let chunk = 8 * 1_024
    private static let signalMask: Int32 = 0x7F
    private static let codeMask: Int32 = 0xFF
    private static let codeShift: Int32 = 8
    private static let millisecondsPerSecond = 1_000.0
    private static let attosecondsPerMillisecond = 1e15

    private struct Progress: Sendable {
        var capture = ChatShellCapture()
        var readersOpen = 2
        var exited = false
        var cancelled = false
        var timedOut = false
    }

    private static let running = Mutex<Set<pid_t>>([])

    public let pid: pid_t
    private let progress = Mutex(Progress())
    private let results: AsyncStream<ChatShellResult>

    private init(pid: pid_t, results: AsyncStream<ChatShellResult>) {
        self.pid = pid
        self.results = results
    }

    public static func defaultShell() -> ChatProgram {
        let environment = ProcessInfo.processInfo.environment
        let path = environment["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
        return ChatProgram(executable: URL(filePath: path), environment: environment)
    }

    public static func start(_ command: String, in folder: String, shell: ChatProgram,
                             timeout: Duration = timeout) throws(ChatShellError) -> ChatShellJob {
        try validate(command, folder: folder)
        let spawned: ChatSpawned
        do {
            spawned = try ChatSpawn.start(shell, arguments: ["-c", command], directory: folder)
        } catch {
            throw ChatShellError("shell_failed: \(error.description)")
        }
        Darwin.close(spawned.pipes.input)
        let (stream, continuation) = AsyncStream.makeStream(of: ChatShellResult.self)
        let job = ChatShellJob(pid: spawned.pid, results: stream)
        _ = running.withLock { $0.insert(spawned.pid) }
        job.read(spawned.pipes.output, label: "out")
        job.read(spawned.pipes.errors, label: "err")
        let started = ContinuousClock.now
        let waiter = Thread { job.wait(started: started, continuation: continuation) }
        waiter.name = "alethe.chat.shell.\(spawned.pid)"
        waiter.start()
        Task { [weak job] in
            try? await Task.sleep(for: timeout)
            job?.end(.timedOut)
        }
        return job
    }

    public func result() async -> ChatShellResult {
        for await result in results { return result }
        return ChatShellResult(exitCode: nil, output: "", cancelled: true)
    }

    public func cancel() {
        end(.cancelled)
    }

    public static func cancelAll() {
        running.withLock { pids in
            for pid in pids { Darwin.kill(-pid, SIGKILL) }
        }
    }

    private static func validate(_ command: String, folder: String) throws(ChatShellError) {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ChatShellError.emptyCommand }
        guard command.utf8.count <= commandLimit else { throw ChatShellError.commandTooLong }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ChatShellError.directoryNotFound
        }
    }

    private func end(_ reason: ChatShellStop) {
        let group = -pid
        progress.withLock { state in
            guard !state.exited, !state.cancelled, !state.timedOut else { return }
            state.timedOut = reason == .timedOut
            state.cancelled = reason == .cancelled
            Darwin.kill(group, SIGKILL)
        }
    }

    private func read(_ descriptor: Int32, label: String) {
        let thread = Thread { [self] in
            var buffer = [UInt8](repeating: 0, count: Self.chunk)
            while true {
                let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress, $0.count) }
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { break }
                progress.withLock { $0.capture.push(buffer[..<count]) }
            }
            Darwin.close(descriptor)
            progress.withLock { $0.readersOpen -= 1 }
        }
        thread.name = "alethe.chat.shell.\(pid).\(label)"
        thread.start()
    }

    private func wait(started: ContinuousClock.Instant, continuation: AsyncStream<ChatShellResult>.Continuation) {
        awaitExit()
        progress.withLock { $0.exited = true }
        let leader = pid
        _ = Self.running.withLock { $0.remove(leader) }
        let code = reap()
        let deadline = ContinuousClock.now.advanced(by: Self.readerGrace)
        while progress.withLock({ $0.readersOpen > 0 }), ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: Self.graceStep)
        }
        let elapsed = ContinuousClock.now - started
        let state = progress.withLock { $0 }
        let output = state.capture.finish()
        let stopped = state.cancelled || state.timedOut
        continuation.yield(ChatShellResult(exitCode: stopped ? nil : code, output: output.text,
                                           truncated: output.truncated, timedOut: state.timedOut,
                                           cancelled: state.cancelled, durationMs: Self.milliseconds(elapsed)))
        continuation.finish()
    }

    private func awaitExit() {
        var info = siginfo_t()
        var result: Int32
        repeat { result = waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT) } while result < 0 && errno == EINTR
    }

    private func reap() -> Int? {
        var status: Int32 = 0
        var result: pid_t
        repeat { result = waitpid(pid, &status, 0) } while result < 0 && errno == EINTR
        guard result == pid, status & Self.signalMask == 0 else { return nil }
        return Int((status >> Self.codeShift) & Self.codeMask)
    }

    private static func milliseconds(_ duration: Duration) -> Double {
        let parts = duration.components
        let whole = Double(parts.seconds) * millisecondsPerSecond
        return (whole + Double(parts.attoseconds) / attosecondsPerMillisecond).rounded()
    }
}
