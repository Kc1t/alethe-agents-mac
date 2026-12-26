import AletheFoundation
import AletheModel
import Foundation

@MainActor
final class SaveFailureNotice {
    private weak var notifier: AgentNotifier?
    private var failing: [ObjectIdentifier: () -> Void] = [:]
    private var toastID: UUID?

    init(notifier: AgentNotifier) {
        self.notifier = notifier
    }

    func watch<Document: VersionedDocument>(_ model: DocumentModel<Document>) {
        let key = ObjectIdentifier(model)
        model.onSaveFailed = { [weak model] reason in
            self.failed(key, reason: reason) { model?.retrySave() }
        }
        model.onSaveRecovered = { self.recovered(key) }
    }

    private func failed(_ key: ObjectIdentifier, reason: String, retry: @escaping () -> Void) {
        let first = failing.isEmpty
        failing[key] = retry
        guard first, let notifier else { return }
        let trimmed = reason.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        let retryNow = InAppToast.Action(label: String(localized: "save.retryNow")) { [weak self] in self?.retryAll() }
        toastID = notifier.post(title: String(localized: "save.failedTitle"),
                                body: String(format: String(localized: "save.failedBody"), trimmed),
                                actions: [retryNow])
    }

    private func recovered(_ key: ObjectIdentifier) {
        guard failing.removeValue(forKey: key) != nil, failing.isEmpty, let notifier else { return }
        if let toastID { notifier.dismissToast(toastID) }
        toastID = nil
        notifier.post(title: String(localized: "save.savedAgainTitle"), body: String(localized: "save.savedAgainBody"))
    }

    private func retryAll() {
        failing.values.forEach { $0() }
    }
}
