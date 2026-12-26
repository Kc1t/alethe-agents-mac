import AletheAgents
import AletheDesign
import SwiftUI

struct UsageAccessSection: View {
    var body: some View {
        Section {
            UsageAccessRows()
        } header: { Text("settings.web.reference.prefs.usageAccess") }
          footer: { Text("settings.web.reference.prefs.usageAccessDesc") }
    }
}

struct UsageAccessRows: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    private var providers: [AgentKind] {
        metrics.isWebInterface ? UsageMonitor.webProviders + [.openrouter] : UsageMonitor.providers
    }

    var body: some View {
        ForEach(providers, id: \.self) { provider in
            Toggle(isOn: access(to: provider)) {
                Text(verbatim: UsageProviderText.name(provider))
                Text(provider.usageReadingHint)
            }
            .disabled(environment.preferences == nil)
            .accessibilityIdentifier("usage.access.\(provider.rawValue)")
        }
    }

    private func access(to provider: AgentKind) -> Binding<Bool> {
        Binding { environment.usage.allows(provider) } set: { on in
            if on { Task { await environment.usage.turnOn(provider) } } else { environment.usage.turnOff(provider) }
        }
    }
}

struct UsageOffNotice: View {
    let provider: AgentKind
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.s)) {
            HStack(spacing: metrics.space(.s)) {
                AgentLogo(agent: provider.rawValue, size: 16)
                Text(verbatim: UsageProviderText.name(provider)).font(metrics.font(.headline))
                Spacer(minLength: 0)
                Button("usage.access.turnOn") { Task { await environment.usage.turnOn(provider) } }
                    .accessibilityIdentifier("usage.turnOn.\(provider.rawValue)")
            }
            Text("usage.access.off").font(metrics.font(.footnote))
            Text(provider.usageReadingHint)
                .font(metrics.font(.footnote)).foregroundStyle(theme[.textTertiary])
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension AgentKind {
    var usageReadingHint: LocalizedStringKey {
        if self == .claude { return "usage.access.hint.claude" }
        if self == .codex { return "usage.access.hint.codex" }
        if self == .kimi { return "usage.access.hint.kimi" }
        if self == .opencode { return "usage.access.hint.opencode" }
        return self == .openrouter ? "usage.access.hint.openrouter" : "usage.access.hint.antigravity"
    }
}
