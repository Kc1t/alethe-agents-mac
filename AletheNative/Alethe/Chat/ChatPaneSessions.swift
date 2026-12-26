import AletheAgents
import AletheChat
import AletheFoundation
import Foundation
import Observation

struct ChatStart: Hashable {
    var agent: ChatAgent
    var permissionMode: ChatPermissionMode
    var folder: String
    var projectId: String?
}

@MainActor
@Observable
final class ChatPaneSessions {
    private static let saveDelay: Duration = .milliseconds(500)

    private(set) var snapshots: [String: ChatSessionSnapshot] = [:]
    @ObservationIgnored let drafts = ChatDraftStore()
    @ObservationIgnored private var sessions: [String: ChatSession] = [:]
    @ObservationIgnored private var store: ChatStore?
    @ObservationIgnored private var index = ChatIndex()
    @ObservationIgnored private var watchers: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var saves: [String: Task<Void, Never>] = [:]

    func attach(_ conversationId: String, environment: AppEnvironment) async {
        if let session = sessions[conversationId] {
            await session.show()
            return
        }
        guard let store = loadStore(environment) else { return }
        if index.entries.isEmpty { index = (try? await store.loadIndex()) ?? ChatIndex() }
        guard sessions[conversationId] == nil,
              var conversation = index.entries.first(where: { $0.conversation.id == conversationId })?.conversation
        else { return }
        conversation.messages = (try? await store.loadMessages(of: conversationId)) ?? []
        await open(conversation, environment: environment)
    }

    func start(_ conversationId: String, with start: ChatStart, environment: AppEnvironment) async {
        guard sessions[conversationId] == nil, loadStore(environment) != nil else { return }
        let now = (Date().timeIntervalSince1970 * 1_000).rounded()
        var conversation = ChatConversation(id: conversationId, agent: start.agent, title: "", cwd: start.folder,
                                            model: start.agent == .claude ? "opus" : "",
                                            permissionMode: start.permissionMode, createdAt: now)
        conversation.projectId = start.projectId
        conversation.untitled = true
        index.entries.insert(ChatIndexEntry(conversation: conversation), at: 0)
        await open(conversation, environment: environment)
    }

    func hide(_ conversationId: String) {
        guard let session = sessions[conversationId] else { return }
        Task { await session.hide() }
    }

    func session(_ conversationId: String) -> ChatSession? {
        sessions[conversationId]
    }

    func attachmentFiles(_ environment: AppEnvironment) -> ChatFiles? {
        loadStore(environment)?.files
    }

    private func open(_ conversation: ChatConversation, environment: AppEnvironment) async {
        let session = ChatSession(conversation: conversation, environment: Self.sessionEnvironment(environment))
        sessions[conversation.id] = session
        snapshots[conversation.id] = await session.snapshot
        watchers[conversation.id] = Task { [weak self] in
            for await snapshot in session.updates {
                self?.received(snapshot)
            }
        }
        await session.show()
    }

    private func received(_ snapshot: ChatSessionSnapshot) {
        let id = snapshot.conversation.id
        snapshots[id] = snapshot
        saves[id]?.cancel()
        saves[id] = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled else { return }
            await self?.save(snapshot.conversation)
        }
    }

    private func save(_ conversation: ChatConversation) async {
        guard let store else { return }
        var summary = conversation
        summary.messages = []
        let entry = ChatIndexEntry(conversation: summary, messageCount: conversation.messages.count)
        if let position = index.entries.firstIndex(where: { $0.conversation.id == conversation.id }) {
            index.entries[position] = entry
        } else {
            index.entries.insert(entry, at: 0)
        }
        let snapshot = index
        try? await store.saveMessages(conversation.messages, of: conversation.id)
        try? await store.saveIndex(snapshot)
    }

    private func loadStore(_ environment: AppEnvironment) -> ChatStore? {
        if let store { return store }
        guard let locations = environment.locations, let profile = environment.profileID else { return nil }
        let created = ChatStore(directory: locations.profileDirectory(profile))
        store = created
        return created
    }

    private static func sessionEnvironment(_ environment: AppEnvironment) -> ChatSessionEnvironment {
        let launcher = environment.agentLauncher
        let paths = [ChatAgent.claude, .codex].reduce(into: [ChatAgent: String]()) { found, agent in
            found[agent] = launcher.executable(for: AgentKind(rawValue: agent.rawValue))
        }
        let base = ProcessInfo.processInfo.environment
        return ChatSessionEnvironment(program: { agent in
            guard let path = paths[agent] else { return nil }
            let folder = URL(filePath: path).deletingLastPathComponent().path(percentEncoded: false)
            var variables = base
            variables["PATH"] = folder + ":" + (base["PATH"] ?? "/usr/bin:/bin")
            return ChatProgram(executable: URL(filePath: path), environment: variables)
        })
    }
}
