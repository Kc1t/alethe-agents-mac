import Darwin
import Foundation

public enum InterruptAction: Equatable, Sendable {
    case forward
    case hint
    case kill
}

public struct InterruptStreak: Sendable {
    public static let window: Duration = .seconds(2)
    public static let hintPress = 2
    public static let killPress = 3

    private var firstAt: ContinuousClock.Instant?
    private var count = 0

    public init() {}

    public mutating func register(_ input: Data, at now: ContinuousClock.Instant) -> InterruptAction {
        guard Self.isInterrupt(input) else { return .forward }
        let continues = firstAt.map { $0.duration(to: now) <= Self.window } ?? false
        if !continues {
            firstAt = now
            count = 0
        }
        count += 1
        guard count < Self.killPress else {
            firstAt = nil
            count = 0
            return .kill
        }
        return count == Self.hintPress ? .hint : .forward
    }

    public static func isInterrupt(_ input: Data) -> Bool {
        if input == Data([0x03]) { return true }
        guard let text = String(data: input, encoding: .utf8) else { return false }
        return text == "\u{1b}[99;5u" || text == "\u{1b}[99;5:1u"
    }
}

public struct InterruptGate: Sendable {
    private var streak = InterruptStreak()
    public private(set) var triggered = false

    public init() {}

    public mutating func register(_ input: Data, at now: ContinuousClock.Instant) -> InterruptAction {
        guard !triggered else { return .forward }
        let action = streak.register(input, at: now)
        if action == .kill { triggered = true }
        return action
    }

    public mutating func trigger() -> Bool {
        guard !triggered else { return false }
        triggered = true
        return true
    }
}

public struct ForceStopText: Sendable {
    public var notice: String
    public var hint: String

    public init(notice: String = "Force kill: process terminated",
                hint: String = "Press ⌃C again to force-stop this terminal") {
        self.notice = notice
        self.hint = hint
    }

    var noticeData: Data { Data("\r\n\u{1b}[33m[\(notice)]\u{1b}[0m\r\n".utf8) }
    var hintData: Data { Data("\r\n\u{1b}[2m\(hint)\u{1b}[22m\r\n".utf8) }
}

public enum ProcessTree {
    public static func descendants(of root: pid_t, parents: [pid_t: pid_t]) -> [pid_t] {
        var children: [pid_t: [pid_t]] = [:]
        for (pid, parent) in parents where pid != parent { children[parent, default: []].append(pid) }
        var result: [pid_t] = []
        var queue = [root]
        var seen: Set<pid_t> = []
        while !queue.isEmpty {
            let pid = queue.removeFirst()
            guard seen.insert(pid).inserted else { continue }
            result.append(pid)
            queue.append(contentsOf: (children[pid] ?? []).sorted())
        }
        return result
    }

    public static func currentParents() -> [pid_t: pid_t] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())]
        var size = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0, size > 0 else { return [:] }
        size += size / 8
        let count = size / MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count)
        guard sysctl(&mib, UInt32(mib.count), &procs, &size, nil, 0) == 0 else { return [:] }
        var parents: [pid_t: pid_t] = [:]
        for proc in procs.prefix(size / MemoryLayout<kinfo_proc>.stride) {
            parents[proc.kp_proc.p_pid] = proc.kp_eproc.e_ppid
        }
        return parents
    }

    public static func kill(_ root: pid_t) {
        guard root > 0 else { return }
        for pid in descendants(of: root, parents: currentParents()).reversed() {
            Darwin.kill(pid, SIGKILL)
        }
        Darwin.kill(-root, SIGKILL)
    }
}
