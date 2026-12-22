import AletheAgents
import AletheIntegrations
import AletheModel
import Foundation

extension AppEnvironment {
    func trustedFolder(for directory: String, agent: AgentKind) -> String? {
        let folders = TrustedFolders(preferences?.document.orchestration?.trustedFolders ?? [])
        guard let folder = folders.folderToTrust(for: directory) else { return nil }
        if agent == .codex { return CodexFolderTrust.isRefused(folder, home: Self.mcpHome) ? nil : folder }
        if agent == .claude, let locations, let profileID {
            let writer = ConfigFileWriter(profileDirectory: locations.profileDirectory(profileID))
            ClaudeFolderTrust(home: Self.mcpHome, writer: writer).accept(folder)
        }
        return folder
    }
}
