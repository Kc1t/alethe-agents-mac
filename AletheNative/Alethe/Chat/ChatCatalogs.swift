import AletheChat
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

    func loadCodexModels(_ fetch: () async -> [CodexModelOption]?) async {
        guard codexModels == nil, !loadingCodex else { return }
        loadingCodex = true
        codexModels = await fetch()
        loadingCodex = false
    }
}
