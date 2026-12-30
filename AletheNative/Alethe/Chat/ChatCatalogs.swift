import AletheChat
import AletheIntegrations
import AletheOrchestrator
import Foundation
import Observation

@MainActor
@Observable
final class ChatCatalogs {
    struct Entry: Equatable {
        var catalog: ChatClaudeCatalog?
        var loading = false
        var failed = false
    }

    private(set) var entries: [String: Entry] = [:]
    private(set) var codexModels: [CodexModelOption]?
    private(set) var codexSkills: [ChatSkill] = []
    @ObservationIgnored private var loadingCodex = false

    func entry(_ folder: String) -> Entry {
        entries[folder] ?? Entry()
    }

    func load(_ folder: String, program: ChatProgram?) async {
        guard entry(folder).catalog == nil else { return }
        await reload(folder, program: program)
    }

    func reload(_ folder: String, program: ChatProgram?) async {
        let current = entry(folder)
        guard !current.loading, let program else { return }
        entries[folder] = Entry(catalog: current.catalog, loading: true)
        do {
            entries[folder] = Entry(catalog: try await ChatCatalogReader.read(program, folder: folder))
        } catch {
            entries[folder] = Entry(catalog: current.catalog, failed: current.catalog == nil)
        }
    }

    func loadCodexSkills() async {
        codexSkills = await ChatCodexSkills.scan()
    }

    func loadCodexModels(_ fetch: () async -> [CodexModelOption]?) async {
        guard codexModels == nil, !loadingCodex else { return }
        loadingCodex = true
        codexModels = await fetch()
        loadingCodex = false
    }
}

enum ChatCodexSkills {
    static func scan() async -> [ChatSkill] {
        let snapshots = (try? await SkillStore().scan()) ?? []
        var seen: Set<String> = []
        return snapshots.filter { $0.agent == .codex || $0.agent == .shared }.flatMap(\.skills)
            .filter { seen.insert($0.name).inserted }
            .map { skill in
                let file = URL(filePath: skill.resolvedPath).appending(path: SkillStore.skillFile)
                return ChatSkill(name: skill.name, description: skill.description,
                                 path: file.path(percentEncoded: false))
            }
    }
}
