import AletheModel
import SwiftUI

struct UIRestoreModifier: ViewModifier {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @State private var restoredProfile: ProfileID?

    func body(content: Content) -> some View {
        content
            .onChange(of: environment.profileID, initial: true) { _, _ in restore() }
            .onChange(of: environment.workspace != nil) { _, _ in restore() }
            .onChange(of: environment.showingHome) { _, _ in save() }
            .onChange(of: environment.rightSidebarTab) { _, _ in save() }
    }

    private func restore() {
        guard metrics.isWebInterface, let profile = environment.profileID, restoredProfile != profile,
              let workspace = environment.workspace else { return }
        restoredProfile = profile
        let saved = UIRestore.read(UserDefaults.standard.data(forKey: UIRestore.key(for: profile)))
        let alwaysHome = environment.preferences?.document.startOnHome == true
        if UIRestore.startsOnHome(alwaysStartOnHome: alwaysHome, saved: saved), !workspace.document.projects.isEmpty {
            environment.showingHome = true
        }
        if let right = saved.rightSidebarMode { environment.rightSidebarTab = right }
    }

    private func save() {
        guard metrics.isWebInterface, let profile = environment.profileID, restoredProfile == profile else { return }
        let key = UIRestore.key(for: profile)
        let previous = UIRestore.read(UserDefaults.standard.data(forKey: key))
        let next = UIRestore.saving(showingHome: environment.showingHome, rightSidebarMode: environment.rightSidebarTab,
                                    leftSidebarTab: nil, previous: previous)
        if let data = try? JSONEncoder().encode(next) { UserDefaults.standard.set(data, forKey: key) }
    }
}

extension View {
    func restoresLastScreen() -> some View { modifier(UIRestoreModifier()) }
}
