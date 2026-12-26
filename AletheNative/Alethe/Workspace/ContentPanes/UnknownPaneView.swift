import AletheDesign
import SwiftUI

struct UnknownPaneView: View {
    let kind: String
    let isFocused: Bool
    let onClose: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(spacing: metrics.space(.m)) {
            Image(systemName: "questionmark.square.dashed")
                .font(metrics.font(.title2))
                .foregroundStyle(theme[.textTertiary])
            Text("pane.unknown.title")
                .font(metrics.font(.body).weight(.medium))
                .foregroundStyle(theme[isFocused ? .textPrimary : .textSecondary])
            Text("pane.unknown.detail")
                .font(metrics.font(.footnote))
                .foregroundStyle(theme[.textSecondary])
                .multilineTextAlignment(.center)
            Text(verbatim: kind)
                .font(metrics.font(.caption).monospaced())
                .foregroundStyle(theme[.textTertiary])
            Button("pane.unknown.close", action: onClose)
                .accessibilityIdentifier("pane.unknown.close")
        }
        .padding(metrics.space(.l))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme[.bgSunken])
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pane.unknown")
    }
}
