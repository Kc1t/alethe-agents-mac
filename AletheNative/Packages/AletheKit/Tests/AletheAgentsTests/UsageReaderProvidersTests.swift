@testable import AletheAgents
import Foundation
import Testing

private final class ProviderProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var allowed: Set<AgentKind>
    private var touched: [String] = []

    init(allowed: Set<AgentKind> = []) { self.allowed = allowed }

    var calls: [String] { lock.withLock { touched } }

    func isAllowed(_ provider: AgentKind) -> Bool { lock.withLock { allowed.contains(provider) } }
    func revoke(_ provider: AgentKind) { lock.withLock { _ = allowed.remove(provider) } }
    func record(_ call: String) { lock.withLock { touched.append(call) } }
}

@Suite struct UsageReaderProvidersTests {
    private let added: [AgentKind] = [.kimi, .opencode, .openrouter]

    private func reader(_ probe: ProviderProbe) -> UsageReader {
        UsageReader(isAllowed: { probe.isAllowed($0) }, detect: { provider in
            probe.record("detect \(provider.rawValue)")
            return true
        }, fetch: { provider, _ in
            probe.record("fetch \(provider.rawValue)")
            return ProviderUsage(agent: provider, status: .ready)
        })
    }

    @Test func kimiOpenCodeAndOpenRouterAreNotReadWhileOff() async {
        let probe = ProviderProbe()
        let reader = reader(probe)
        #expect(await reader.signedIn(among: added).isEmpty)
        for provider in added { #expect(await reader.usage(of: provider, executable: "/bin/false") == nil) }
        let balance = await reader.reading(.openrouter) { () -> Int in
            probe.record("openrouter")
            return 1
        }
        #expect(balance == nil)
        #expect(probe.calls.isEmpty, "no file, keychain, command or request is touched")
    }

    @Test func anAllowedOpenRouterIsReadAndOneTurnedOffMeanwhileIsDropped() async {
        let probe = ProviderProbe(allowed: [.openrouter])
        let reader = reader(probe)
        #expect(await reader.reading(.openrouter) { 7 } == 7)
        #expect(await reader.reading(.openrouter) { () -> Int in
            probe.revoke(.openrouter)
            return 8
        } == nil)
        #expect(await reader.reading(.kimi) { 9 } == nil)
    }

    @Test func kimiAndOpenCodeReportTheirOwnSignInWhenAllowed() async {
        let open = UsageReader(isAllowed: { _ in true })
        #expect(await open.signedIn(among: [.kimi, .opencode]) == [.kimi, .opencode])
        let closed = UsageReader(isAllowed: { _ in false })
        #expect(await closed.signedIn(among: [.kimi, .opencode]).isEmpty)
        #expect(await closed.usage(of: .kimi, executable: nil) == nil)
        #expect(await closed.usage(of: .opencode, executable: "/bin/false") == nil)
    }
}
