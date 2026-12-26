import Foundation

public enum ResumeReadiness: Sendable {
    case waiting
    case ready
    case failed
}

public enum ResumeStatus: String, Sendable {
    case queued
    case sending
    case sent
    case failed
}

@MainActor
public struct ResumeIO {
    public var exists: (WorkingAgentRef) -> Bool
    public var focus: (WorkingAgentRef) -> Void
    public var isReady: (WorkingAgentRef) -> ResumeReadiness
    public var quietFor: (WorkingAgentRef) -> Duration
    public var submit: (WorkingAgentRef, String) async -> Bool
    public var elapsed: () -> Duration
    public var sleep: (Duration) async -> Void

    public init(exists: @escaping (WorkingAgentRef) -> Bool, focus: @escaping (WorkingAgentRef) -> Void,
                isReady: @escaping (WorkingAgentRef) -> ResumeReadiness,
                quietFor: @escaping (WorkingAgentRef) -> Duration,
                submit: @escaping (WorkingAgentRef, String) async -> Bool, elapsed: @escaping () -> Duration,
                sleep: @escaping (Duration) async -> Void) {
        self.exists = exists
        self.focus = focus
        self.isReady = isReady
        self.quietFor = quietFor
        self.submit = submit
        self.elapsed = elapsed
        self.sleep = sleep
    }
}

@MainActor
public enum ResumeRun {
    public static let readyQuiet: Duration = .seconds(2)
    public static let readyTimeout: Duration = .seconds(30)
    static let poll: Duration = .milliseconds(250)

    public static func run(_ targets: [WorkingAgentRef], message: String, io: ResumeIO,
                           progress: (WorkingAgentRef, ResumeStatus) -> Void = { _, _ in }) async -> Int {
        var sent = 0
        for target in targets {
            let delivered = await resume(target, message: message, io: io, progress: progress)
            progress(target, delivered ? .sent : .failed)
            if delivered { sent += 1 }
        }
        return sent
    }

    private static func resume(_ target: WorkingAgentRef, message: String, io: ResumeIO,
                               progress: (WorkingAgentRef, ResumeStatus) -> Void) async -> Bool {
        guard io.exists(target) else { return false }
        progress(target, .sending)
        io.focus(target)
        guard await wait(io, until: { io.isReady(target) != .waiting }),
              io.isReady(target) == .ready else { return false }
        _ = await wait(io, until: { io.quietFor(target) >= readyQuiet })
        return await io.submit(target, message)
    }

    private static func wait(_ io: ResumeIO, until done: () -> Bool) async -> Bool {
        let deadline = io.elapsed() + readyTimeout
        while io.elapsed() < deadline {
            if done() { return true }
            await io.sleep(poll)
        }
        return done()
    }
}
