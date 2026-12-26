import AletheChat
import Foundation

@MainActor
final class ChatDraftStore {
    private let defaults: UserDefaults
    private var drafts: ChatDrafts
    private var saveTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        drafts = ChatDrafts(data: defaults.data(forKey: ChatDrafts.storageKey))
    }

    func text(for composerKey: String) -> String {
        drafts.text(for: composerKey)
    }

    func save(_ text: String, for composerKey: String) {
        let now = (Date().timeIntervalSince1970 * 1_000).rounded()
        guard drafts.save(text, for: composerKey, at: now) else { return }
        saveTask?.cancel()
        guard !text.isEmpty else {
            flush()
            return
        }
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: ChatDrafts.saveDelay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    func flush() {
        saveTask = nil
        defaults.set(drafts.encoded(), forKey: ChatDrafts.storageKey)
    }
}
