@testable import AletheAgents
import Foundation
import Testing

private final class Probe: @unchecked Sendable {
    private let lock = NSLock()
    private var allowed: Set<AgentKind>
    private var touched: [String] = []

    init(allowed: Set<AgentKind>) { self.allowed = allowed }

    var calls: [String] { lock.withLock { touched } }

    func isAllowed(_ provider: AgentKind) -> Bool { lock.withLock { allowed.contains(provider) } }
    func revoke(_ provider: AgentKind) { lock.withLock { _ = allowed.remove(provider) } }
    func record(_ call: String) { lock.withLock { touched.append(call) } }
}

@Suite struct UsageReaderTests {
    private let providers: [AgentKind] = [.claude, .codex, .antigravity]

    private func reader(_ probe: Probe, during: @escaping @Sendable (AgentKind) -> Void = { _ in }) -> UsageReader {
        UsageReader(isAllowed: { probe.isAllowed($0) }, detect: { provider in
            probe.record("detect \(provider.rawValue)")
            during(provider)
            return true
        }, fetch: { provider, _ in
            probe.record("fetch \(provider.rawValue)")
            during(provider)
            return ProviderUsage(agent: provider, status: .ready)
        })
    }

    @Test func nothingIsReadWhileEveryProviderIsOff() async {
        let probe = Probe(allowed: [])
        let reader = reader(probe)
        #expect(await reader.signedIn(among: providers).isEmpty)
        for provider in providers { #expect(await reader.usage(of: provider, executable: "/bin/false") == nil) }
        #expect(probe.calls.isEmpty, "neither the credentials nor the provider are touched")
    }

    @Test func onlyTheAllowedProviderIsRead() async {
        let probe = Probe(allowed: [.codex])
        let reader = reader(probe)
        #expect(await reader.signedIn(among: providers) == [.codex])
        #expect(await reader.usage(of: .claude, executable: nil) == nil)
        #expect(await reader.usage(of: .codex, executable: nil)?.status == .ready)
        #expect(probe.calls == ["detect codex", "fetch codex"])
    }

    @Test func aReadingThatArrivesAfterTurningOffIsDropped() async {
        let detecting = Probe(allowed: [.claude])
        #expect(await reader(detecting, during: detecting.revoke).signedIn(among: [.claude]).isEmpty)
        let fetching = Probe(allowed: [.claude])
        #expect(await reader(fetching, during: fetching.revoke).usage(of: .claude, executable: nil) == nil)
        #expect(fetching.calls == ["fetch claude"])
    }
}
