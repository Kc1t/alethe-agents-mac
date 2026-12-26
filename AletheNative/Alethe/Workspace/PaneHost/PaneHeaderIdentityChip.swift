import AletheDesign
import AletheModel
import SwiftUI

struct PaneHeaderIdentityChip: View {
    let tab: PaneTab
    let isFocused: Bool
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        HStack(spacing: metrics.space(.s)) {
            Image(systemName: tab.agent == "shell" ? "terminal" : "sparkles")
                .font(metrics.font(size: 11, weight: .medium))
                .foregroundStyle(theme[AgentTokens.accent(for: tab.agent)])
            Text(verbatim: environment.terminals.displayName(of: tab))
                .font(metrics.font(size: 12, weight: .medium))
                .foregroundStyle(theme[isFocused ? .fg : .fgMuted])
                .lineLimit(1)
            if let folder = tab.workingDirectory, !folder.isEmpty {
                Text(verbatim: URL(filePath: folder).lastPathComponent)
                    .font(metrics.monoFont(size: 10, weight: .regular))
                    .foregroundStyle(theme[.fgFaint])
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, metrics.space(.s))
                    .padding(.vertical, metrics.size(1))
                    .background(theme[.panel], in: Capsule())
                    .frame(maxWidth: metrics.size(240), alignment: .leading)
                    .help(Text(verbatim: folder))
            }
        }
        .padding(.horizontal, metrics.space(.s))
        .padding(.vertical, metrics.space(.xxs))
        .background(theme[.bgElevated].opacity(0.92), in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.sm)).strokeBorder(theme[.border]))
    }
}
