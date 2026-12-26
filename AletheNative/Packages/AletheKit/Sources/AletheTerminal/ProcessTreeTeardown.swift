import Darwin
import Foundation
import Synchronization

public final class ProcessTreeTeardown: Sendable {
    public static let pollInterval: Duration = .milliseconds(50)
    private static let reapPatience: Duration = .seconds(2)

    private struct Member: Hashable, Sendable {
        let pid: pid_t
        let startSeconds: Int
        let startMicroseconds: Int32
    }

    private let root: Member?
    private let members: [Member]
    private let rootReleased = Mutex(false)

    public init(root pid: pid_t) {
        let tree = pid > 0 ? ProcessTree.descendants(of: pid, parents: ProcessTree.currentParents()) : []
        root = Self.identify(pid)
        members = tree.reversed().compactMap(Self.identify)
    }

    public var survivors: [pid_t] {
        members.filter(Self.isRunning).map(\.pid)
    }

    public var hasSurvivors: Bool {
        members.contains(where: Self.isRunning) || awaitsReaping
    }

    private var awaitsReaping: Bool {
        guard let root, rootReleased.withLock({ $0 }), Self.identify(root.pid) == root else { return false }
        var status: Int32 = 0
        return waitpid(root.pid, &status, WNOHANG) != root.pid && Self.identify(root.pid) == root
    }

    public func hangUp() {
        send(SIGHUP)
    }

    public func killRemaining() {
        send(SIGKILL)
        _ = awaitsReaping
    }

    public func releaseRoot() {
        rootReleased.withLock { $0 = true }
        _ = awaitsReaping
    }

    public func killRemaining(after grace: Duration) {
        Task.detached { [self] in
            try? await Task.sleep(for: grace)
            killRemaining()
            let clock = ContinuousClock()
            let deadline = clock.now + Self.reapPatience
            while hasSurvivors, clock.now < deadline {
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    public static func finish(_ teardowns: [ProcessTreeTeardown], grace: Duration, limit: Duration) async {
        let clock = ContinuousClock()
        let deadline = clock.now + limit
        await waitForExit(teardowns, until: min(clock.now + grace, deadline))
        teardowns.forEach { $0.killRemaining() }
        await waitForExit(teardowns, until: deadline)
    }

    private static func waitForExit(_ teardowns: [ProcessTreeTeardown], until deadline: ContinuousClock.Instant) async {
        let clock = ContinuousClock()
        while teardowns.contains(where: \.hasSurvivors), clock.now < deadline {
            try? await Task.sleep(for: pollInterval)
        }
    }

    private func send(_ signal: Int32) {
        for member in currentTree() where Self.isRunning(member) { kill(member.pid, signal) }
        if let root, Self.isRunning(root) { kill(-root.pid, signal) }
    }

    private func currentTree() -> [Member] {
        guard let root, Self.isRunning(root) else { return members }
        let joined = ProcessTree.descendants(of: root.pid, parents: ProcessTree.currentParents())
        let late = joined.reversed().compactMap(Self.identify).filter { !members.contains($0) }
        return late + members
    }

    private static func isRunning(_ member: Member) -> Bool {
        guard let info = processInfo(member.pid) else { return false }
        return Int32(info.kp_proc.p_stat) != SZOMB && identity(of: info) == member
    }

    private static func identify(_ pid: pid_t) -> Member? {
        processInfo(pid).map(identity)
    }

    private static func identity(of info: kinfo_proc) -> Member {
        let start = info.kp_proc.p_starttime
        return Member(pid: info.kp_proc.p_pid, startSeconds: start.tv_sec, startMicroseconds: start.tv_usec)
    }

    private static func processInfo(_ pid: pid_t) -> kinfo_proc? {
        guard pid > 0 else { return nil }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0, size > 0, info.kp_proc.p_pid == pid else {
            return nil
        }
        return info
    }
}
