import AletheAgents
import AletheDesign
import AletheFoundation
import AletheIntegrations
import AletheModel
import AppKit
import SwiftUI

extension AppEnvironment {
    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    var mcpStore: McpStore? {
        guard let locations, let profileID else { return nil }
        var home = McpHome.current()
        #if DEBUG
        if UserDefaults.standard.string(forKey: "AletheIntegrationsHome") != nil {
            home = McpHome(home: Self.integrationsHome)
        }
        #endif
        return McpStore(home: home, writer: ConfigFileWriter(profileDirectory: locations.profileDirectory(profileID)))
    }

    func greetLaunch() {
        guard let preferences, let workspace else { return }
        var greeting = LaunchGreeting.none
        let hasProjects = !workspace.document.projects.isEmpty
        preferences.update { greeting = $0.recordLaunch(version: Self.appVersion, hasProjects: hasProjects) }
        guard editorRequest == nil else { return }
        if case .onboarding = greeting, Self.greets("AletheUITestOnboarding") {
            editorRequest = .onboarding
        } else if case .welcomeBack(let welcome) = greeting, Self.greets("AletheUITestWelcome") {
            editorRequest = .welcome(welcome)
        } else {
        }
    }

    private static func greets(_ testFlag: String) -> Bool {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "AletheDataRoot") != nil {
            return UserDefaults.standard.bool(forKey: testFlag)
        }
        #endif
        return true
    }
}
