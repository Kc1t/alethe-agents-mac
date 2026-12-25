import AletheAgents
import AletheModel
import AletheRemote
import Foundation

@MainActor
final class RemoteAppWorkspace: RemoteWorkspaceSource {
    private weak var environment: AppEnvironment?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func sharedTabs() async -> [RemoteSharedTab] {
        guard let document = environment?.workspace?.document else { return [] }
        return document.remoteSharedTerminals.map { shared in
            RemoteSharedTab(terminalID: shared.tab.id.rawValue, agent: shared.tab.agent, cwd: shared.cwd,
                            sessionID: shared.tab.sessionID.flatMap { $0.isEmpty ? nil : $0 })
        }
    }

    func snapshot() async -> RemoteWorkspaceSnapshot {
        guard let environment, let document = environment.workspace?.document else {
            return RemoteWorkspaceSnapshot(groups: [], projects: [])
        }
        return Self.snapshot(of: document, names: environment.terminals)
    }

    static func snapshot(of document: WorkspaceDocument, names: TerminalRegistry) -> RemoteWorkspaceSnapshot {
        let groups = document.groups.map {
            RemoteWorkspaceSnapshot.Group(id: $0.id.rawValue, name: $0.name, color: $0.color?.rawValue)
        }
        let projects = document.projects.map { project in
            let chats = document.remoteSharedTerminals(in: project).map { shared in
                RemoteWorkspaceSnapshot.Chat(id: shared.tab.id.rawValue, ptyId: shared.tab.id.rawValue,
                                             name: names.displayName(of: shared.tab), agent: shared.tab.agent,
                                             terminalId: shared.paneID.rawValue)
            }
            return RemoteWorkspaceSnapshot.Project(id: project.id.rawValue, name: project.name,
                                                   groupId: document.groupID(holding: project.id)?.rawValue,
                                                   color: project.color.rawValue, chats: chats)
        }
        return RemoteWorkspaceSnapshot(groups: groups, projects: projects)
    }

    func appearance() async -> RemoteAppearance {
        guard let environment, let preferences = environment.preferences?.document else { return .fallback }
        let language = environment.launchLanguage == .system
            ? Bundle.main.preferredLocalizations.first
            : environment.launchLanguage.rawValue
        return .resolved(uiTheme: preferences.themeID, appIconTheme: preferences.iconTheme.rawValue,
                         language: language, motionPreference: environment.reducesMotion ? "reduced" : "animated")
    }

    func transcript(for tab: RemoteSharedTab, since: UInt64?, limit: Int) async throws -> RemoteTranscript {
        let kind = AgentKind(rawValue: tab.agent)
        let snapshot = await Task.detached(priority: .utility) {
            Handoff.transcriptSnapshot(agent: kind, folder: tab.cwd, session: tab.sessionID, since: since, limit: limit)
        }.value
        return RemoteTranscript(sessionId: snapshot.sessionID, revision: snapshot.revision,
                                unchanged: snapshot.unchanged,
                                messages: snapshot.messages.map(Self.message))
    }

    func activeQuestions(for tab: RemoteSharedTab) async -> RemoteQuestionSet? {
        let kind = AgentKind(rawValue: tab.agent)
        let active = await Task.detached(priority: .utility) {
            Handoff.activeQuestions(agent: kind, folder: tab.cwd, session: tab.sessionID)
        }.value
        return active.map { RemoteQuestionSet(id: $0.id, questions: $0.questions.map(Self.question)) }
    }

    nonisolated static func message(_ event: Handoff.Event) -> RemoteTranscript.Message {
        RemoteTranscript.Message(role: event.role.rawValue, text: event.text, questionSetId: event.questionSetID,
                                 questions: event.questions?.map(question))
    }

    nonisolated static func question(_ question: Handoff.RemoteQuestion) -> RemoteQuestion {
        RemoteQuestion(id: question.id, header: question.header, question: question.question,
                       multiSelect: question.multiSelect,
                       options: question.options.map {
                           RemoteQuestionOption(label: $0.label, description: $0.description)
                       })
    }
}
