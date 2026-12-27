import AletheFoundation
import Darwin
import Foundation
import Synchronization

struct ShellSpawn: Sendable {
    var command: String
    var cwd: String
    var shell: String
    var environment: [String: String]
    var label: String
}

final class ShellProcess: Sendable {
    static let wrapper = #"exec "$0" -l -c "$1""#

    let pid: pid_t
    private let registry: WorkerRegistry?
    private let state = Mutex(State())

    private struct State {
        var output: [UInt8] = []
        var exitStatus: Int32?
        var readerDone = false
        var groupGone = false
    }

    private init(pid: pid_t, registry: WorkerRegistry?) {
        self.pid = pid
        self.registry = registry
    }

    static func start(_ spawn: ShellSpawn, registry: WorkerRegistry?,
                      onExit: @escaping @Sendable (Int32?) -> Void) throws(OrchestratorToolError) -> ShellProcess {
        let spawned = try ShellPTY.spawn(["-c", wrapper, spawn.shell, spawn.command], in: spawn.cwd,
                                         environment: spawn.environment)
        Diagnostics.shared.recordSpawn("shell started pid=\(spawned.pid) shell=\(spawn.label) cwd=\(spawn.cwd)",
                                       domain: .orchestrator)
        registry?.add(record(spawned.pid, shell: spawn.shell, label: spawn.label))
        let process = ShellProcess(pid: spawned.pid, registry: registry)
        process.read(spawned.terminal, label: spawn.label)
        process.reap(label: spawn.label, onExit: onExit)
        return process
    }

    private static func record(_ pid: pid_t, shell: String, label: String) -> WorkerRecord {
        let executables = Set(["/bin/sh", shell, WorkerProcessTable.executable(of: pid)].compactMap(\.self))
        let started = WorkerProcessTable.process(pid)?.startTime ?? ProcessStartTime(seconds: 0, microseconds: 0)
        return WorkerRecord(pid: pid, groupID: pid, executables: executables.sorted(), startTime: started, jobID: label)
    }

    func output(maxBytes: Int) -> String {
        let bytes = state.withLock { Array($0.output.suffix(max(maxBytes, 0))) }
        var start = bytes.startIndex
        while start < bytes.endIndex, bytes[start] & 0xC0 == 0x80 { start += 1 }
        return Self.decoded(bytes[start...])
    }

    static func decoded(_ bytes: ArraySlice<UInt8>) -> String {
        var decoder = UTF8()
        var iterator = bytes.makeIterator()
        var text = String.UnicodeScalarView()
        while true {
            let result = decoder.decode(&iterator)
            if case .scalarValue(let scalar) = result {
                text.append(scalar)
            } else if case .error = result {
                text.append("\u{FFFD}")
            } else {
                return String(text)
            }
        }
    }

    func stop(grace: Duration, drain: Duration) async {
        guard !isFinished || groupAlive else { return }
        Darwin.kill(-pid, SIGINT)
        await settle(within: grace, groupToo: true)
        forceEnd()
        await settle(within: drain, groupToo: false)
    }

    private func forceEnd() {
        state.withLock { state in
            if state.exitStatus == nil {
                WorkerProcessTable.killTree(leader: pid, leaderAlive: true)
            } else if !state.groupGone, Darwin.kill(-pid, 0) == 0 {
                _ = Darwin.kill(-pid, SIGKILL)
            }
        }
    }

    static func exitCode(_ status: Int32) -> Int32 {
        let signal = status & 0x7F
        return signal == 0 ? (status >> 8) & 0xFF : 128 + signal
    }

    private var hasExited: Bool { state.withLock { $0.exitStatus != nil } }

    private var isFinished: Bool { state.withLock { $0.exitStatus != nil && $0.readerDone } }

    private var groupAlive: Bool { !state.withLock { $0.groupGone } && Darwin.kill(-pid, 0) == 0 }

    private func settle(within limit: Duration, groupToo: Bool) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: limit)
        while clock.now < deadline, !(hasExited && (!groupToo || !groupAlive)) {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private func append(_ bytes: ArraySlice<UInt8>) {
        state.withLock { state in
            state.output.append(contentsOf: bytes)
            let excess = state.output.count - OrchestratorShells.outputBytes
            if excess > 0 { state.output.removeFirst(excess) }
        }
    }

    private func read(_ descriptor: Int32, label: String) {
        let thread = Thread { [self] in
            var buffer = [UInt8](repeating: 0, count: 16 * 1024)
            var first = true
            while true {
                let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress, $0.count) }
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { break }
                if first, let executable = WorkerProcessTable.executable(of: pid) {
                    registry?.noteExecutable(executable, for: pid)
                }
                first = false
                append(buffer.prefix(count))
            }
            Darwin.close(descriptor)
            state.withLock { $0.readerDone = true }
        }
        thread.name = "alethe.orchestrator.shell.\(label)"
        thread.start()
    }

    private func reap(label: String, onExit: @escaping @Sendable (Int32?) -> Void) {
        let thread = Thread { [self] in
            var info = siginfo_t()
            while waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT) < 0, errno == EINTR {}
            let status = state.withLock { state -> Int32? in
                var raw: Int32 = 0
                var result: pid_t
                repeat { result = waitpid(pid, &raw, 0) } while result < 0 && errno == EINTR
                state.exitStatus = result == pid ? raw : -1
                return result == pid ? raw : nil
            }
            registry?.remove(pid: pid)
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(1))
            while !state.withLock({ $0.readerDone }), clock.now < deadline { Thread.sleep(forTimeInterval: 0.02) }
            onExit(status.map(Self.exitCode))
            while Darwin.kill(-pid, 0) == 0 { Thread.sleep(forTimeInterval: 1) }
            state.withLock { $0.groupGone = true }
        }
        thread.name = "alethe.orchestrator.shell-exit.\(label)"
        thread.start()
    }
}
