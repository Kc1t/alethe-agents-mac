import AletheAgents
import Foundation

enum UsageProviderText {
    private static let cardNames: [AgentKind: String] = [
        .claude: "claude code", .kimi: "Kimi Code", .opencode: "OpenCode Go",
    ]
    private static let vendors: [AgentKind: String] = [
        .claude: "Anthropic", .codex: "OpenAI", .antigravity: "Google", .kimi: "Moonshot AI", .opencode: "OpenCode",
        .openrouter: "OpenRouter",
    ]

    static func name(_ provider: AgentKind) -> String {
        provider == .openrouter ? "OpenRouter" : AgentLabels.name(for: provider.rawValue)
    }

    static func title(_ provider: AgentKind) -> String {
        provider == .kimi || provider == .opencode ? cardName(provider) : name(provider)
    }

    static func cardName(_ provider: AgentKind) -> String {
        cardNames[provider] ?? provider.rawValue
    }

    static func vendor(_ provider: AgentKind) -> String {
        vendors[provider] ?? "OpenAI"
    }

    static func ownStatus(_ provider: AgentKind, _ status: ProviderUsage.Status?) -> String? {
        if provider == .kimi, status == .noAuth { return String(localized: "usage.kimi.notSignedIn") }
        guard provider == .opencode else { return nil }
        if status == .noAuth { return String(localized: "usage.opencode.notSignedIn") }
        if status == .noSubscription { return String(localized: "usage.opencode.noGo") }
        return status == .noCLI ? String(localized: "usage.opencode.notInstalled") : nil
    }

    static func signInHint(_ provider: AgentKind, _ status: ProviderUsage.Status?) -> String? {
        if provider == .kimi { return String(localized: "usage.kimi.hint") }
        guard provider == .opencode else { return nil }
        return status == .noSubscription ? "" : String(localized: "usage.opencode.hint")
    }

    static func statusLine(_ provider: AgentKind, _ status: ProviderUsage.Status) -> String {
        if let own = ownStatus(provider, status) { return own }
        if status == .noCLI { return String(localized: "usage.noCLI") }
        if status == .noAuth { return String(localized: "usage.noAuth") }
        guard case .unavailable(let reason) = status else { return "" }
        return String(format: String(localized: "usage.unavailable"), reason)
    }
}
