import Foundation

public struct UsageReader: Sendable {
    public typealias Permission = @Sendable (AgentKind) async -> Bool

    private let isAllowed: Permission
    private let detect: @Sendable (AgentKind) -> Bool
    private let fetch: @Sendable (AgentKind, String?) async -> ProviderUsage

    public init(isAllowed: @escaping Permission) {
        self.init(isAllowed: isAllowed, detect: { Self.readsItsOwnSignIn.contains($0) || AIUsage.isAuthenticated($0) },
                  fetch: Self.fetchUsage)
    }

    init(isAllowed: @escaping Permission, detect: @escaping @Sendable (AgentKind) -> Bool,
         fetch: @escaping @Sendable (AgentKind, String?) async -> ProviderUsage) {
        self.isAllowed = isAllowed
        self.detect = detect
        self.fetch = fetch
    }

    public func signedIn(among providers: [AgentKind]) async -> Set<AgentKind> {
        var found: Set<AgentKind> = []
        for provider in providers {
            let isSignedIn = await whileAllowed(provider) { [detect] in
                await Task.detached { detect(provider) }.value
            }
            if isSignedIn == true { found.insert(provider) }
        }
        return found
    }

    public func usage(of provider: AgentKind, executable: String?) async -> ProviderUsage? {
        await whileAllowed(provider) { [fetch] in await fetch(provider, executable) }
    }

    public func reading<Value: Sendable>(_ provider: AgentKind, _ read: @Sendable () async -> Value) async -> Value? {
        await whileAllowed(provider, read)
    }

    static let readsItsOwnSignIn: Set<AgentKind> = [.kimi, .opencode]

    private func whileAllowed<Value: Sendable>(_ provider: AgentKind,
                                               _ read: @Sendable () async -> Value) async -> Value? {
        guard await isAllowed(provider) else { return nil }
        let value = await read()
        return await isAllowed(provider) ? value : nil
    }

    private static func fetchUsage(_ provider: AgentKind, executable: String?) async -> ProviderUsage {
        if case .claude = provider {
            await AIUsage.claude()
        } else if case .codex = provider {
            await AIUsage.codex(executable: executable)
        } else if case .antigravity = provider {
            await AIUsage.antigravity(executable: executable)
        } else if case .kimi = provider {
            await KimiUsage.usage()
        } else if case .opencode = provider {
            await OpenCodeUsage.usage(executable: executable)
        } else {
            ProviderUsage(agent: provider, status: .unavailable("provider"))
        }
    }
}
