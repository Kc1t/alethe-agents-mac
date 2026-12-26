import AletheFoundation
import Foundation

public actor ChatSession {
    public nonisolated let id: String
    public nonisolated let updates: AsyncStream<ChatSessionSnapshot>
    let environment: ChatSessionEnvironment
    private let continuation: AsyncStream<ChatSessionSnapshot>.Continuation
    var state: ChatStreamState
    var approvals: [ChatApproval] = []
    var error: String?
    var process: ChatProcess?
    var runningKey: ChatProcessKey?
    var codex = ChatCodexLink()
    var startGeneration = 0
    var cancelledStart: Int?
    var starting = false
    var controlCount = 0
    private var shown = false
    private var flushTask: Task<Void, Never>?
    private var idleTask: Task<Void, Never>?

    public init(conversation: ChatConversation, environment: ChatSessionEnvironment) {
        id = conversation.id
        state = ChatStreamState(conversation: conversation)
        self.environment = environment
        let stream = AsyncStream.makeStream(of: ChatSessionSnapshot.self, bufferingPolicy: .bufferingNewest(1))
        updates = stream.stream
        continuation = stream.continuation
    }

    deinit {
        continuation.finish()
    }

    public var snapshot: ChatSessionSnapshot {
        ChatSessionSnapshot(conversation: state.conversation, live: state.live, approvals: approvals,
                            error: error, isRunning: process != nil)
    }

    public func show() {
        shown = true
        scheduleIdleStop()
    }

    public func hide() {
        shown = false
        scheduleIdleStop()
    }

    public func stop() async {
        guard let running = process else { return }
        detach()
        await running.stop()
        guard process == nil else { return }
        ChatTurns.applyProcessExit(&state, code: nil, at: environment.now())
        publish()
    }

    public func setModel(_ model: String) {
        state.conversation.model = model
        publish()
    }

    public func setEffort(_ effort: String?) {
        state.conversation.effort = effort.flatMap { $0.isEmpty ? nil : $0 }
        publish()
    }

    public func clearError() {
        error = nil
        publish()
    }

    func publish() {
        flushTask?.cancel()
        flushTask = nil
        continuation.yield(snapshot)
        scheduleIdleStop()
    }

    func publishSoon() {
        guard flushTask == nil else { return }
        let window = environment.batchWindow
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: window)
            guard !Task.isCancelled else { return }
            await self?.publish()
        }
    }

    private var isIdle: Bool {
        process != nil && !shown && !state.live.busy && approvals.isEmpty
    }

    private func scheduleIdleStop() {
        guard isIdle else {
            idleTask?.cancel()
            idleTask = nil
            return
        }
        guard idleTask == nil else { return }
        let delay = environment.idleStop
        idleTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.stopIfIdle()
        }
    }

    private func stopIfIdle() async {
        idleTask = nil
        guard isIdle else { return }
        await stop()
    }
}
