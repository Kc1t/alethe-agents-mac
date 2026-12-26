import AletheChat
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

    func entry(_ folder: String) -> Entry {
        entries[folder] ?? Entry()
    }

    func load(_ folder: String, program: ChatProgram?, force: Bool = false) async {
        let current = entry(folder)
        guard !current.loading, force || current.catalog == nil, let program else { return }
        entries[folder] = Entry(catalog: current.catalog, loading: true)
        do {
            entries[folder] = Entry(catalog: try await ChatCatalogReader.read(program, folder: folder))
        } catch {
            entries[folder] = Entry(catalog: current.catalog, failed: current.catalog == nil)
        }
    }
}
