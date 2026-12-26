import AletheAgents
import AletheChat
import AletheFoundation
import AletheModel
import Foundation

extension ChatPaneSessions {
    func beginSwitch(_ session: ChatSessionImport, as id: String, reclaiming lock: ChatSwitchLock,
                     environment: AppEnvironment) -> Task<String?, Never> {
        switching.insert(id)
        let importing = Task {
            await self.continueSession(session, as: id, reclaiming: lock, environment: environment)
        }
        loads[id] = Task { _ = await importing.value }
        return Task {
            let found = await importing.value
            loads[id] = nil
            if found == id || found == nil { switching.remove(id) }
            return found
        }
    }

    private func continueSession(_ session: ChatSessionImport, as id: String, reclaiming lock: ChatSwitchLock,
                                 environment: AppEnvironment) async -> String? {
        guard let store = loadStore(environment) else { return nil }
        await loadIndex(store)
        if let existing = ChatTerminalSwitch.existing(session, in: index.entries.map(\.conversation)) {
            await load(existing, environment: environment)
            if lock == .reclaim { await self.session(existing)?.reclaim() }
            return existing
        }
        let transcript = session.agent == .claude ? await Self.transcript(of: session) : []
        let now = (Date().timeIntervalSince1970 * 1_000).rounded()
        let conversation = ChatTerminalSwitch.conversation(session, id: id,
                                                           permissionMode: .standard, now: now,
                                                           transcript: transcript)
        await open(conversation, environment: environment)
        await save(conversation)
        if session.agent == .codex { await self.session(conversation.id)?.open() }
        return conversation.id
    }

    func continuation(of source: ChatConversation, in agent: ChatAgent,
                      environment: AppEnvironment) async -> String? {
        guard let store = loadStore(environment) else { return nil }
        await loadIndex(store)
        let now = (Date().timeIntervalSince1970 * 1_000).rounded()
        let label = source.agent == .codex ? "Codex" : "Claude Code"
        let moved = ChatConversationMoves.continuation(of: source, id: ChatIdentifier.make(), agent: agent,
                                                       agentLabel: label, now: now)
        await open(moved, environment: environment)
        await save(moved)
        return moved.id
    }

    func history(for pane: PaneID, projectId: String?, query: String) -> [ChatConversation] {
        let elsewhere = Set(panes.filter { $0.key != pane }.map(\.value))
        let current = index.entries.map { entry in
            guard let shown = snapshots[entry.conversation.id]?.conversation else { return entry }
            var summary = shown
            summary.messages = []
            return ChatIndexEntry(conversation: summary,
                                  messageCount: max(shown.messages.count, entry.messageCount ?? 0))
        }
        return ChatConversationMoves.history(current, projectId: projectId, query: query, shownElsewhere: elsewhere)
    }

    nonisolated private static func transcript(of session: ChatSessionImport) async -> [JSONObject] {
        await Task.detached {
            SessionCosts.transcript(.claude, sessionID: session.sessionId, cwd: session.cwd)
                .map { ChatTranscript.read(atPath: $0) } ?? []
        }.value
    }
}
