import AletheFoundation
import Foundation

public actor ChatSession {
    nonisolated public let id: String
    nonisolated public let updates: AsyncStream<ChatSessionSnapshot>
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
    var queued: [ChatQueuedMessage]
    var steering: [String: String] = [:]
    var steerRequests: [Int: String] = [:]
    var heldForSteering = false
    var shellJob: ChatShellJob?
    var runningShell = false
    var controlReplies: [String: CheckedContinuation<JSONObject?, Never>] = [:]
    private var shown = false
    private var flushTask: Task<Void, Never>?
    private var idleTask: Task<Void, Never>?
    private var idleGeneration = 0

    public init(conversation: ChatConversation, environment: ChatSessionEnvironment,
                queued: [ChatQueuedMessage] = []) {
        id = conversation.id
        self.queued = queued
        state = ChatStreamState(conversation: conversation)
        self.environment = environment
        let stream = AsyncStream.makeStream(of: ChatSessionSnapshot.self, bufferingPolicy: .bufferingNewest(1))
        updates = stream.stream
        continuation = stream.continuation
    }

    deinit {
        continuation.finish()
        process?.terminate()
        shellJob?.cancel()
    }

    public var snapshot: ChatSessionSnapshot {
        var current = ChatSessionSnapshot(conversation: state.conversation, live: state.live, approvals: approvals,
                                          error: error, isRunning: process != nil)
        current.queued = queued
        current.steering = Set(steering.keys)
        return current
    }

    public func show() {
        shown = true
        scheduleIdleStop()
    }

    public func hide() {
        shown = false
        scheduleIdleStop()
    }

    public func open() async {
        guard !state.live.busy, state.conversation.openedInTerminalAt == nil else { return }
        do {
            try await ensureProcess()
        } catch {
            let message = String(describing: error)
            guard message != ChatSessionError.cancelled.description else { return }
            self.error = message
            publish()
        }
    }

    public func stop() async {
        _ = cancelShell()
        if starting { cancelStart() }
        let running = process
        detach(.cancelled)
        await running?.stop()
        guard process == nil else { return }
        settleExit(code: nil)
        publish()
    }

    public func setModel(_ model: String) async {
        let hadEffort = state.conversation.effort?.isEmpty == false
        state.conversation.model = model
        state.conversation.effort = nil
        publish()
        guard !hadEffort, state.conversation.agent == .claude, process != nil else { return }
        let running = process
        let reply = await control(["subtype": .string("set_model"), "model": .string(model)])
        if reply.response != nil, running === process { runningKey?.model = model }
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
            idleGeneration += 1
            return
        }
        guard idleTask == nil else { return }
        idleGeneration += 1
        let generation = idleGeneration
        let delay = environment.idleStop
        idleTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            await self?.stopIfIdle(generation)
        }
    }

    private func stopIfIdle(_ generation: Int) async {
        guard generation == idleGeneration else { return }
        idleTask = nil
        guard isIdle else { return }
        await stop()
    }
}
