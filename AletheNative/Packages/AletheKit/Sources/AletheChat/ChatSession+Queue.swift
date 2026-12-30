import AletheFoundation
import Foundation

extension ChatSession {
    public func submit(_ text: String, attachments: [ChatAttachment] = []) async {
        let prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        guard state.live.busy || !queued.isEmpty else {
            await send(prompt, attachments: attachments)
            return
        }
        queued.append(ChatQueuedMessage(id: nextQueueId(), text: prompt, attachments: attachments))
        publish()
        if !state.live.busy { await flushQueue(resume: true) }
    }

    public func unqueue(_ queuedId: String) {
        guard steering[queuedId] == nil else { return }
        queued.removeAll { $0.id == queuedId }
        publish()
    }

    public func sendQueuedNow(_ queuedId: String) async {
        guard !isInTerminal, let item = queued.first(where: { $0.id == queuedId }), steering[queuedId] == nil else {
            return
        }
        guard state.live.busy else {
            take(queuedId)
            await send(item.text, attachments: item.attachments)
            return
        }
        guard process != nil, !starting, !state.live.interrupting, !runningShell,
              ChatQueue.joinsRunningTurn(item.text) else { return }
        guard state.conversation.agent == .codex else {
            steerClaude(item)
            return
        }
        await steerCodex(item)
    }

    func flushQueue(resume: Bool = false) async {
        guard !isInTerminal, let first = queued.first, !state.live.busy, steering.isEmpty else { return }
        if !resume, ChatQueue.lastTurnStopped(state.conversation) { return }
        take(first.id)
        await send(first.text, attachments: first.attachments)
    }

    func turnEnded() {
        guard !queued.isEmpty else { return }
        Task { [weak self] in await self?.flushQueue() }
    }

    func steerEvent(_ event: JSONObject) -> Bool {
        let type = event["type"]?.stringValue
        if type == "system", event["subtype"]?.stringValue == "task_started" {
            if !steering.isEmpty { freeClaudeTurn() }
            return false
        }
        guard type == "user", event["isReplay"].isTrue, let uuid = event["uuid"]?.nonEmptyString,
              let queuedId = steering.first(where: { $0.value == uuid })?.key else { return false }
        land(queuedId)
        return true
    }

    func keepsTurnForSteering(_ event: JSONObject) -> Bool {
        guard event["type"]?.stringValue == "result" else { return false }
        heldForSteering = !steering.isEmpty
        return heldForSteering
    }

    func releaseHeldTurn() {
        steering = [:]
        heldForSteering = false
        state.live = state.live.afterTurn
        publish()
    }

    func steerAnswered(_ message: JSONObject) -> Bool {
        guard message["method"] == nil, let request = message["id"]?.intValue,
              let queuedId = steerRequests.removeValue(forKey: request) else { return false }
        guard message["error"] == nil else {
            steering[queuedId] = nil
            publish()
            turnEnded()
            return true
        }
        land(queuedId)
        return true
    }

    private func steerClaude(_ item: ChatQueuedMessage) {
        let uuid = UUID().uuidString.lowercased()
        steering[item.id] = uuid
        publish()
        let limit = environment.imageLimit
        let content = ChatTurnInput.claudeContent(item.text, attachments: item.attachments, limit: limit)
        do {
            try write(ClaudeChatReplies.steer(content, uuid: uuid))
            freeClaudeTurn()
        } catch {
            steering[item.id] = nil
            publish()
        }
    }

    private func steerCodex(_ item: ChatQueuedMessage) async {
        let skills = await skills(for: item.text)
        guard let threadId = codex.threadId, let turnId = state.live.turnId, steering[item.id] == nil,
              queued.contains(where: { $0.id == item.id }) else { return }
        let request = codex.takeRequest()
        steering[item.id] = turnId
        steerRequests[request] = item.id
        publish()
        let input = ChatTurnInput.codexInput(item.text, attachments: item.attachments, skills: skills)
        do {
            try write(CodexChatThread.steer(request, threadId: threadId, input: input, turnId: turnId))
        } catch {
            steerRequests[request] = nil
            steering[item.id] = nil
            publish()
        }
    }

    private func freeClaudeTurn() {
        try? write(ClaudeChatReplies.backgroundTasks(nextControlId("background")))
    }

    private func land(_ queuedId: String) {
        guard let item = take(queuedId) else { return }
        let now = environment.now()
        let message = ChatUserMessage(id: "u-\(ChatNumber.text(now))", text: item.text, at: now,
                                      attachments: item.attachments.isEmpty ? nil : item.attachments)
        state.conversation.interject(message)
        heldForSteering = false
        state.live.busy = true
        publish()
    }

    @discardableResult
    private func take(_ queuedId: String) -> ChatQueuedMessage? {
        let item = queued.first { $0.id == queuedId }
        queued.removeAll { $0.id == queuedId }
        steering[queuedId] = nil
        publish()
        return item
    }

    private func nextQueueId() -> String {
        let base = "q-\(ChatNumber.text(environment.now()))"
        let taken = Set(queued.map(\.id))
        var candidate = base
        var count = 0
        while taken.contains(candidate) {
            count += 1
            candidate = "\(base)-\(count)"
        }
        return candidate
    }
}
