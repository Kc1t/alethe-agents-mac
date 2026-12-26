import AletheGit
import AletheGitControl
import AletheModel
import Foundation

struct GitSuggestProgram: Sendable {
    var program: URL
    var environment: [String: String]
}

extension GitControlModel {
    static var suggestProgram: (@MainActor (String) -> GitSuggestProgram?)?
    static var codexModels: (@MainActor () async -> [CommitSuggestModel])?

    convenience init(project: Project, nested: Bool) {
        self.init(folder: URL(filePath: project.folder, directoryHint: .isDirectory), discoversNested: nested)
    }

    var selectedRepository: DiscoveredRepository? {
        repositories.first { $0.root.path == root?.path }
    }

    var otherRepositoriesWithChanges: Int {
        repositories.filter { $0.root.path != root?.path && (changeCounts[$0.root.path] ?? 0) > 0 }.count
    }

    var hasChangesToDescribe: Bool {
        status.map { GitRepositoryDiscovery.changeCount($0) > 0 } ?? false
    }

    func startNested() async {
        do throws(GitError) {
            repositories = try await GitRepositoryDiscovery.discover(folder)
        } catch {
            repositories = []
            closeRepository()
            self.error = Self.describe(error)
            return
        }
        guard let first = repositories.first(where: { $0.root.path == pickedRoot }) ?? repositories.first else {
            closeRepository()
            return
        }
        if first.root.path != root?.path { open(first.root) }
        startCounting()
        await refresh()
    }

    private func closeRepository() {
        stop()
        root = nil
        repository = nil
        status = nil
        phase = .notARepository
    }

    func rediscover() async {
        if discoversNested { await startNested() } else { await refresh() }
    }

    func selectRepository(_ selected: DiscoveredRepository) {
        guard selected.root.path != root?.path, !busy, !suggesting else { return }
        pickedRoot = selected.root.path
        message = ""
        amend = false
        error = nil
        open(selected.root)
        Task { await refresh() }
    }

    private func open(_ root: URL) {
        self.root = root
        status = nil
        repository = GitRepositories.shared.repository(at: root)
        watch(root)
    }

    private func startCounting() {
        countTask?.cancel()
        let roots = repositories.prefix(GitRepositoryDiscovery.countedRepositories).map(\.root)
        guard roots.count > 1 else {
            changeCounts = [:]
            return
        }
        countTask = Task { [weak self] in
            while !Task.isCancelled, self != nil {
                for root in roots {
                    guard let status = try? await GitRepositories.shared.repository(at: root).status() else { continue }
                    let count = GitRepositoryDiscovery.changeCount(status)
                    if self?.changeCounts[root.path] != count { self?.changeCounts[root.path] = count }
                }
                try? await Task.sleep(for: GitRepositoryDiscovery.countInterval)
            }
        }
    }

    func suggestMessage() {
        guard !suggesting, hasChangesToDescribe, let repository else { return }
        let engine = suggestEngine
        guard let program = Self.suggestProgram?(engine.agent) else {
            error = Self.describeSuggest(.notFound(agent: engine.agent))
            return
        }
        suggesting = true
        error = nil
        Task {
            do throws(CommitSuggestError) {
                let suggested = try await CommitSuggest.suggest(repository: repository, engine: engine,
                                                                program: program.program,
                                                                environment: program.environment)
                if repository === self.repository {
                    message = suggested.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            } catch {
                self.error = Self.describeSuggest(error)
            }
            suggesting = false
        }
    }

    static func describeSuggest(_ failure: CommitSuggestError) -> String {
        let title = String(localized: "git.suggest.failed")
        return title + "\n" + suggestDetail(failure)
    }

    private static func suggestDetail(_ failure: CommitSuggestError) -> String {
        if case .notFound(let agent) = failure, agent == "codex" { return String(localized: "git.suggest.noCodex") }
        if case .notFound = failure { return String(localized: "git.suggest.noClaude") }
        if failure == .nothingToCommit { return String(localized: "git.suggest.nothing") }
        if failure == .timeout { return String(localized: "git.suggest.timeout") }
        if failure == .invalidModel { return String(localized: "git.suggest.invalidModel") }
        if failure == .invalidAgent { return "invalid_agent" }
        return "commit_suggest_failed"
    }
}

extension CommitSuggestEngine {
    static let defaultsKey = "gitControl." + storageKey

    static var stored: CommitSuggestEngine {
        read(UserDefaults.standard.data(forKey: defaultsKey))
    }

    static func store(_ engine: CommitSuggestEngine) {
        UserDefaults.standard.set(engine.encoded, forKey: defaultsKey)
    }
}
