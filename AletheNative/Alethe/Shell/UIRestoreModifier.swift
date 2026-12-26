import AletheModel
import SwiftUI

struct UIRestoreModifier: ViewModifier {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @MainActor private static var restored: Set<String> = []

    func body(content: Content) -> some View {
        content
            .onChange(of: environment.profileID, initial: true) { _, _ in restore() }
            .onChange(of: environment.workspace != nil) { _, _ in restore() }
            .onChange(of: environment.showingHome) { _, _ in save() }
            .onChange(of: environment.rightSidebarTab) { _, _ in save() }
    }

    private func restore() {
        guard metrics.isWebInterface, let profile = environment.profileID, let workspace = environment.workspace,
              Self.restored.insert(storageKey(for: profile)).inserted else { return }
        let saved = UIRestore.read(UserDefaults.standard.data(forKey: storageKey(for: profile)))
        if UIRestore.startsOnHome(alwaysStartOnHome: false, saved: saved), !workspace.document.projects.isEmpty {
            environment.showingHome = true
        }
        if let right = saved.rightSidebarMode { environment.rightSidebarTab = right }
    }

    private func storageKey(for profile: ProfileID) -> String {
        UIRestore.key(for: profile, root: environment.locations?.root.path ?? "")
    }

    private func save() {
        guard metrics.isWebInterface, let profile = environment.profileID,
              Self.restored.contains(storageKey(for: profile)) else { return }
        let key = storageKey(for: profile)
        let previous = UIRestore.read(UserDefaults.standard.data(forKey: key))
        let next = UIRestore.saving(showingHome: environment.showingHome, rightSidebarMode: environment.rightSidebarTab,
                                    leftSidebarTab: nil, previous: previous)
        if let data = try? JSONEncoder().encode(next) { UserDefaults.standard.set(data, forKey: key) }
    }
}

extension View {
    func restoresLastScreen() -> some View { modifier(UIRestoreModifier()) }
}
