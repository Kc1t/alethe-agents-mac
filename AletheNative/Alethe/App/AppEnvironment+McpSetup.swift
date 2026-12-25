import AletheIntegrations
import AletheModel
import Foundation

extension AppEnvironment {
    func makeMcpModel(profileDirectory: URL, preferences: PreferencesModel) -> McpManagerModel {
        let model = McpManagerModel(
            store: McpStore(home: Self.mcpHome, writer: ConfigFileWriter(profileDirectory: profileDirectory)),
            registry: McpRegistry(profileDirectory: profileDirectory),
            healthAvailable: !Self.integrationsHomeOverridden,
            scope: preferences.document.mcpDefaultScope == McpScope.project.rawValue ? .project : .global
        )
        model.onScopeChange = { [weak preferences] scope in
            preferences?.update { $0.mcpDefaultScope = scope == .global ? nil : scope.rawValue }
        }
        return model
    }

    func offerMcpIntro() {
        guard features.isOn(.mcp), preferences?.document.mcpOnboardingSeen != true, Self.showsMcpIntro,
              let store = mcp?.store else { return }
        if case .onboarding = editorRequest {
            preferences?.update { $0.mcpOnboardingSeen = true }
            return
        }
        Task {
            guard let snapshots = try? await store.scan(scope: .global, repository: nil) else { return }
            if snapshots.contains(where: { $0.sources.contains(where: \.exists) }) {
                if editorRequest == nil { editorRequest = .mcpIntro }
            } else {
                preferences?.update { $0.mcpOnboardingSeen = true }
            }
        }
    }

    private static var showsMcpIntro: Bool {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "AletheDataRoot") != nil {
            return UserDefaults.standard.bool(forKey: "AletheUITestMcpIntro")
        }
        #endif
        return true
    }
}
