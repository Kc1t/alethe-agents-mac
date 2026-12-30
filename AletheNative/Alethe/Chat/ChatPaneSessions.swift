import AletheAgents
import AletheChat
import AletheFoundation
import AletheIntegrations
import AletheModel
import AletheTerminal
import AppKit
import Foundation
import Observation

struct ChatStart: Hashable {
    var agent: ChatAgent
    var permissionMode: ChatPermissionMode
    var folder: String
    var projectId: String?
    var model: String?
}

@MainActor
@Observable
final class ChatPaneSessions {
    private static let saveDelay: Duration = .milliseconds(500)
    private static let noticeLength = 140

    private(set) var snapshots: [String: ChatSessionSnapshot] = [:]
    @ObservationIgnored let drafts = ChatDraftStore()
    @ObservationIgnored let catalogs = ChatCatalogs()
    @ObservationIgnored private var sessions: [String: ChatSession] = [:]
    @ObservationIgnored private var store: ChatStore?
    private(set) var index = ChatIndex()
    @ObservationIgnored private var watchers: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var saves: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var visible: Set<String> = []
    @ObservationIgnored private(set) var panes: [PaneID: String] = [:]
    @ObservationIgnored var loads: [String: Task<Void, Never>] = [:]
    var switching: Set<String> = []
    @ObservationIgnored private(set) var indexLoaded = false
    @ObservationIgnored var plans: [String: ChatStart] = [:]
    @ObservationIgnored private weak var notifier: AgentNotifier?

    func attach(_ conversationId: String, pane: PaneID, environment: AppEnvironment) async {
        if let previous = panes[pane], previous != conversationId,
           !panes.contains(where: { $0.key != pane && $0.value == previous }) {
            hide(previous)
        }
        panes[pane] = conversationId
        visible.insert(conversationId)
        notifier = environment.notifier
        if let session = sessions[conversationId] {
            await session.show()
            return
        }
        if let running = loads[conversationId] {
            await running.value
            return
        }
        let loading = Task { await self.load(conversationId, environment: environment) }
        loads[conversationId] = loading
        await loading.value
        loads[conversationId] = nil
    }

    func start(_ conversationId: String, with start: ChatStart, environment: AppEnvironment) async {
        await loads[conversationId]?.value
        guard sessions[conversationId] == nil, !switching.contains(conversationId),
              let store = loadStore(environment) else { return }
        await loadIndex(store)
        guard let saved = try? await store.loadMessages(of: conversationId),
              sessions[conversationId] == nil else { return }
        let now = (Date().timeIntervalSince1970 * 1_000).rounded()
        var conversation = ChatConversation(id: conversationId, agent: start.agent, title: "", cwd: start.folder,
                                            model: start.model ?? (start.agent == .claude ? "opus" : ""),
                                            permissionMode: start.permissionMode, createdAt: now)
        conversation.projectId = start.projectId
        conversation.untitled = true
        conversation.messages = saved
        plans[conversationId] = nil
        index.entries.insert(ChatIndexEntry(conversation: conversation), at: 0)
        await open(conversation, environment: environment)
        await save(conversation)
    }

    func prune(keeping kept: Set<PaneID>) {
        let closed = panes.filter { !kept.contains($0.key) }
        for pane in closed.keys { panes.removeValue(forKey: pane) }
        let shown = Set(panes.values)
        for conversationId in Set(closed.values) where !shown.contains(conversationId) {
            visible.remove(conversationId)
            guard let session = sessions[conversationId] else { continue }
            Task { await session.stop() }
        }
    }

    func hide(_ conversationId: String) {
        visible.remove(conversationId)
        guard let session = sessions[conversationId] else { return }
        Task { await session.hide() }
    }

    func session(_ conversationId: String) -> ChatSession? {
        sessions[conversationId]
    }

    func attachmentFiles(_ environment: AppEnvironment) -> ChatFiles? {
        loadStore(environment)?.files
    }

    func spinOff(_ offer: ChatOffer, from source: ChatConversation, environment: AppEnvironment) async -> String? {
        guard ChatOffer.answer(offer.toolID, in: source) == .waiting, let store = loadStore(environment),
              let origin = sessions[source.id] else { return nil }
        await loadIndex(store)
        let now = (Date().timeIntervalSince1970 * 1_000).rounded()
        let made = offer.conversation(from: source, id: ChatIdentifier.make(), at: now)
        guard await origin.recordOffer(offer.toolID, chat: made.id) else { return nil }
        index.entries.insert(ChatIndexEntry(conversation: made), at: 0)
        await open(made, environment: environment)
        let session = sessions[made.id]
        let brief = offer.brief
        Task { await session?.send(brief) }
        return made.id
    }

    func load(_ conversationId: String, environment: AppEnvironment) async {
        guard let store = loadStore(environment) else { return }
        await loadIndex(store)
        guard sessions[conversationId] == nil,
              var conversation = index.entries.first(where: { $0.conversation.id == conversationId })?.conversation
        else { return }
        conversation.messages = (try? await store.loadMessages(of: conversationId)) ?? []
        await open(conversation, environment: environment)
    }

    func loadIndex(_ store: ChatStore) async {
        guard !indexLoaded, let loaded = try? await store.loadIndex(), !indexLoaded else { return }
        let known = Set(loaded.entries.map(\.conversation.id))
        let added = index.entries.filter { !known.contains($0.conversation.id) }
        index = loaded
        index.entries.insert(contentsOf: added, at: 0)
        indexLoaded = true
    }

    func open(_ conversation: ChatConversation, environment: AppEnvironment) async {
        guard sessions[conversation.id] == nil else { return }
        let session = ChatSession(conversation: conversation, environment: Self.sessionEnvironment(environment),
                                  queued: index.queued[conversation.id] ?? [])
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
        let asked = snapshots[id].map { snapshot.approvals.count > $0.approvals.count } ?? false
        snapshots[id] = snapshot
        index.queued[id] = snapshot.queued.isEmpty ? nil : snapshot.queued
        if asked { announce(snapshot) }
        saves[id]?.cancel()
        saves[id] = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled else { return }
            await self?.save(snapshot.conversation)
        }
    }

    private func announce(_ snapshot: ChatSessionSnapshot) {
        guard let approval = snapshot.approvals.last,
              !visible.contains(snapshot.conversation.id) || !NSApp.isActive else { return }
        let agent = approval.agent == .codex ? "Codex" : "Claude"
        let question = approval.questions?.first?.question
        let title = question == nil ? format("chat.approval.asks", agent, approval.tool)
            : format("chat.question.title", agent)
        let body = [snapshot.conversation.title, String((question ?? approval.detail).prefix(Self.noticeLength))]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        notifier?.post(title: title, body: body, agent: approval.agent.rawValue)
    }

    func save(_ conversation: ChatConversation) async {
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
        guard indexLoaded else { return }
        try? await store.saveIndex(snapshot)
    }

    func loadStore(_ environment: AppEnvironment) -> ChatStore? {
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
        var base = ProcessInfo.processInfo.environment
        for key in AgentLauncher.scrubbedVariables { base.removeValue(forKey: key) }
        let variables = base
        var session = ChatSessionEnvironment(program: { agent in
            paths[agent].map { loginShell(running: $0, environment: variables) }
        })
        session.tools = ChatOrchestrationLaunch.tools(environment)
        session.skills = { await ChatCodexSkills.scan() }
        session.shell = { await chatShell(environment: variables) }
        return session
    }

    nonisolated private static let loginPath = Task { await CommandLineTool.loginShellPath() }

    nonisolated private static func chatShell(environment: [String: String]) async -> ChatProgram {
        var variables = environment
        if let path = await loginPath.value { variables["PATH"] = path }
        return ChatProgram(executable: URL(filePath: ShellLaunch.userShell), environment: variables)
    }

    nonisolated private static func loginShell(running path: String, environment: [String: String]) -> ChatProgram {
        let folder = URL(filePath: path).deletingLastPathComponent().path(percentEncoded: false)
        var variables = environment
        variables["PATH"] = folder + ":" + (environment["PATH"] ?? "/usr/bin:/bin")
        var program = ChatProgram(executable: URL(filePath: "/bin/zsh"), environment: variables)
        program.leadingArguments = ["-l", "-c", #"exec "$0" "$@""#, path]
        return program
    }
}
