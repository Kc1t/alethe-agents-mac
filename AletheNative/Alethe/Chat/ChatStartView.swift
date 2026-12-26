import AletheChat
import AletheDesign
import SwiftUI

struct ChatStartView: View {
    @Binding var agent: ChatAgent
    @Binding var fullAccess: Bool
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(spacing: metrics.space(.m)) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(metrics.font(.title2))
                .foregroundStyle(theme[.textTertiary])
            Text("chat.start.title")
                .font(metrics.font(.body).weight(.medium))
                .foregroundStyle(theme[.textPrimary])
            Picker("chat.start.agent", selection: $agent) {
                Text(verbatim: "Claude").tag(ChatAgent.claude)
                Text(verbatim: "Codex").tag(ChatAgent.codex)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("chat.start.agent")
            Toggle("chat.fullAccess", isOn: $fullAccess)
                .accessibilityIdentifier("chat.fullAccess")
            Text("chat.fullAccess.detail")
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textSecondary])
                .multilineTextAlignment(.center)
        }
        .padding(metrics.space(.l))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
