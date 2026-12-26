import AletheAgents
import AletheDesign
import SwiftUI

struct OpenRouterStat {
    let label: LocalizedStringKey
    let value: String?
    var critical = false
}

struct OpenRouterMeter: Identifiable {
    let label: String
    let value: String
    let percent: Double
    var token = ThemeToken.accent
    var reset: String?
    var resetsAt: Date?

    var id: String { "\(label)|\(value)" }

    init(label: String, used: Double, total: Double, reset: String? = nil, resetsAt: Date? = nil) {
        self.label = label
        value = "\(UsageFormat.usd(used)) / \(UsageFormat.usd(total))"
        percent = total > 0 ? used / total * 100 : 0
        self.reset = reset
        self.resetsAt = resetsAt
    }

    init(model: OpenRouterUsage.ModelSpend, spent30d: Double) {
        label = model.model.split(separator: "/").last.map(String.init) ?? model.model
        value = UsageFormat.usd(model.usage)
        percent = spent30d > 0 ? model.usage / spent30d * 100 : 0
        token = .fgFaint
    }

    static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
}

struct OpenRouterMeterRow: View {
    let meter: OpenRouterMeter
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: metrics.size(7)) {
            HStack(alignment: .firstTextBaseline, spacing: metrics.size(8)) {
                Text(verbatim: meter.label).font(metrics.font(size: 11.5)).foregroundStyle(theme[.textSecondary])
                    .lineLimit(1)
                Group {
                    if let reset = meter.reset { Text(verbatim: reset) }
                    if let resetsAt = meter.resetsAt { Text(resetsAt, style: .relative) }
                }
                .font(metrics.monoFont(size: 9.5)).foregroundStyle(theme[.textQuaternary]).lineLimit(1)
                Spacer(minLength: 0)
                Text(verbatim: meter.value).font(metrics.monoFont(size: 11)).foregroundStyle(theme[.fgMuted])
                    .lineLimit(1)
            }
            GeometryReader { geometry in
                RoundedRectangle(cornerRadius: metrics.size(3)).fill(theme[.bgElevated])
                RoundedRectangle(cornerRadius: metrics.size(3)).fill(theme[level])
                    .frame(width: geometry.size.width * min(1, max(0, meter.percent / 100)))
            }
            .frame(height: metrics.size(6))
        }
    }

    private var level: ThemeToken {
        guard meter.token == .accent else { return meter.token }
        return meter.percent >= 80 ? .statusOffline : meter.percent >= 50 ? .statusWaiting : .accent
    }
}

struct OpenRouterKeyForm: View {
    let hasKey: Bool
    var onDone: () -> Void = {}
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var value = ""
    @State private var busy = false
    @State private var problem: OpenRouterUsage.KeyCheck?

    private var entered: Bool { !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(6)) {
            Text(hasKey ? LocalizedStringKey("usage.openrouter.keyReplaceTitle")
                 : LocalizedStringKey("usage.openrouter.keyAddTitle"))
                .font(metrics.font(size: 12, weight: .semibold)).foregroundStyle(theme[.fgMuted])
            Text("usage.openrouter.keyHint").font(metrics.font(size: 11)).foregroundStyle(theme[.textTertiary])
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: metrics.size(6)) {
                SecureField(text: $value, prompt: Text(verbatim: "sk-or-v1-…")) {
                    Text("usage.openrouter.keyAddTitle")
                }
                    .textFieldStyle(.roundedBorder).disabled(busy).onSubmit(save)
                    .accessibilityIdentifier("usage.openrouter.keyField")
                Button("usage.openrouter.keySave", action: save).disabled(busy || !entered)
                if hasKey { Button("usage.openrouter.keyRemove", action: remove).disabled(busy) }
            }
            .buttonStyle(AletheButtonStyle(size: .small))
            if let problem {
                Text(Self.message(problem)).font(metrics.font(size: 11)).foregroundStyle(theme[.statusStopped])
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, metrics.size(10))
        .overlay(alignment: .top) { theme[.borderSubtle].frame(height: metrics.size(1)) }
    }

    private func save() {
        let key = value
        guard !busy, entered else { return }
        busy = true
        problem = nil
        Task {
            let outcome = await environment.usage.saveOpenRouterManagementKey(key)
            busy = false
            problem = outcome
            guard outcome == nil else { return }
            value = ""
            onDone()
        }
    }

    private func remove() {
        busy = true
        problem = nil
        Task {
            let removed = await environment.usage.removeOpenRouterManagementKey()
            busy = false
            problem = removed ? nil : .other
            if removed { onDone() }
        }
    }

    static func message(_ problem: OpenRouterUsage.KeyCheck) -> LocalizedStringKey {
        if problem == .notManagement { return "usage.openrouter.keyErrorNotManagement" }
        if problem == .rejected { return "usage.openrouter.keyErrorRejected" }
        if problem == .network { return "usage.openrouter.keyErrorNetwork" }
        return problem == .invalidFormat ? "usage.openrouter.keyErrorFormat" : "usage.openrouter.keyErrorOther"
    }
}
