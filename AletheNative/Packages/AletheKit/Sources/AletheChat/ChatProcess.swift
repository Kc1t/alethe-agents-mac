import AletheFoundation
import Darwin
import Foundation
import Synchronization

public enum ChatProcessOutput: Hashable, Sendable {
    case event(JSONObject)
    case exit(code: Int32?)
}

public struct ChatProgram: Hashable, Sendable {
    public var executable: URL
    public var environment: [String: String]
    public var leadingArguments: [String] = []

    public init(executable: URL, environment: [String: String]) {
        self.executable = executable
        self.environment = environment
    }
}

public struct ChatProcessError: Error, Hashable, Sendable, CustomStringConvertible {
    public static let notRunning = ChatProcessError("chat_not_running")

    public let description: String

    init(_ description: String) {
        self.description = description
    }
}

public final class ChatProcess: Sendable {
    public static let grace: Duration = .seconds(2)
    private static let pollInterval: Duration = .milliseconds(25)

    public let pid: pid_t
    public let output: AsyncStream<ChatProcessOutput>
    private let input: Mutex<Int32?>
    private let ending: ChatProcessEnding

    private init(pid: pid_t, input: Int32, output: AsyncStream<ChatProcessOutput>, ending: ChatProcessEnding) {
        self.pid = pid
        self.input = Mutex(input)
        self.output = output
        self.ending = ending
    }

    deinit {
        if let descriptor = input.withLock({ $0 }) { Darwin.close(descriptor) }
        if !ending.hasExited { Darwin.kill(-pid, SIGKILL) }
    }

    public static func start(_ program: ChatProgram, arguments: [String],
                             directory: String) throws(ChatProcessError) -> ChatProcess {
        let spawned = try ChatSpawn.start(program, arguments: arguments, directory: directory)
        let (stream, continuation) = AsyncStream.makeStream(of: ChatProcessOutput.self)
        let ending = ChatProcessEnding(pid: spawned.pid, continuation: continuation)
        ChatLineReader.start(descriptor: spawned.pipes.output, label: "\(spawned.pid).out", ending: ending,
                             parse: { ChatJSONLine.event(from: $0) }, done: { ending.outputClosed() })
        ChatLineReader.start(descriptor: spawned.pipes.errors, label: "\(spawned.pid).err", ending: ending,
                             parse: { ChatJSONLine.errorEvent(from: $0) }, done: { ending.errorsClosed() })
        return ChatProcess(pid: spawned.pid, input: spawned.pipes.input, output: stream, ending: ending)
    }

    public var hasExited: Bool { ending.hasExited }

    public func terminate() {
        closeInput()
        guard !ending.hasExited else { return }
        Darwin.kill(-pid, SIGTERM)
    }

    public func write(_ message: JSONObject) throws {
        let bytes = [UInt8](ChatJSONLine.render(message))
        try input.withLock { current in
            guard let descriptor = current else { throw ChatProcessError.notRunning }
            try Self.write(bytes, to: descriptor)
        }
    }

    public func stop(grace: Duration = ChatProcess.grace) async {
        closeInput()
        guard !ending.hasExited else { return }
        Darwin.kill(-pid, SIGTERM)
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: grace)
        while clock.now < deadline, !ending.hasExited {
            do {
                try await Task.sleep(for: Self.pollInterval)
            } catch {
                break
            }
        }
        guard !ending.hasExited else { return }
        Darwin.kill(-pid, SIGKILL)
    }

    private func closeInput() {
        let descriptor = input.withLock { current -> Int32? in
            defer { current = nil }
            return current
        }
        if let descriptor { Darwin.close(descriptor) }
    }

    private static func write(_ bytes: [UInt8], to descriptor: Int32) throws {
        var offset = 0
        while offset < bytes.count {
            let written = bytes.withUnsafeBufferPointer { buffer -> Int in
                guard let base = buffer.baseAddress else { return 0 }
                return Darwin.write(descriptor, base + offset, buffer.count - offset)
            }
            if written > 0 {
                offset += written
                continue
            }
            let code = errno
            if written < 0, code == EINTR { continue }
            guard code != EPIPE, code != EBADF else { throw ChatProcessError.notRunning }
            throw ChatProcessError(String(cString: strerror(code)))
        }
    }
}

final class ChatProcessEnding: Sendable {
    private struct Streams {
        var errorsOpen = true
        var reaped = false
    }

    private static let errorDrain: Duration = .milliseconds(250)
    private static let drainStep: TimeInterval = 0.01
    private static let signalMask: Int32 = 0x7F
    private static let codeMask: Int32 = 0xFF
    private static let codeShift: Int32 = 8

    private let pid: pid_t
    private let continuation: AsyncStream<ChatProcessOutput>.Continuation
    private let streams = Mutex(Streams())

    init(pid: pid_t, continuation: AsyncStream<ChatProcessOutput>.Continuation) {
        self.pid = pid
        self.continuation = continuation
    }

    var hasExited: Bool { streams.withLock { $0.reaped } }

    func yield(_ event: JSONObject) {
        continuation.yield(.event(event))
    }

    func errorsClosed() {
        streams.withLock { $0.errorsOpen = false }
    }

    func outputClosed() {
        let code = reap()
        streams.withLock { $0.reaped = true }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: Self.errorDrain)
        while streams.withLock({ $0.errorsOpen }), clock.now < deadline {
            Thread.sleep(forTimeInterval: Self.drainStep)
        }
        continuation.yield(.exit(code: code))
        continuation.finish()
    }

    private func reap() -> Int32? {
        var status: Int32 = 0
        var result: pid_t
        repeat { result = waitpid(pid, &status, 0) } while result < 0 && errno == EINTR
        guard result == pid, status & Self.signalMask == 0 else { return nil }
        return (status >> Self.codeShift) & Self.codeMask
    }
}

enum ChatLineReader {
    private static let chunk = 64 * 1_024

    static func start(descriptor: Int32, label: String, ending: ChatProcessEnding,
                      parse: @escaping @Sendable (String) -> JSONObject?, done: @escaping @Sendable () -> Void) {
        let thread = Thread {
            readLines(descriptor) { line in
                if let event = parse(line) { ending.yield(event) }
            }
            Darwin.close(descriptor)
            done()
        }
        thread.name = "alethe.chat.\(label)"
        thread.start()
    }

    static func readLines(_ descriptor: Int32, onLine: (String) -> Void) {
        var pending: [UInt8] = []
        var buffer = [UInt8](repeating: 0, count: chunk)
        while true {
            let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress, $0.count) }
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { break }
            pending.append(contentsOf: buffer.prefix(count))
            var start = pending.startIndex
            while let newline = pending[start...].firstIndex(of: ChatJSONLine.newline) {
                onLine(String(validating: pending[start..<newline], as: UTF8.self) ?? "")
                start = newline + 1
            }
            pending.removeSubrange(..<start)
        }
        if !pending.isEmpty { onLine(String(validating: pending, as: UTF8.self) ?? "") }
    }
}
