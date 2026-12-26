import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

struct ChatPaneHeader: View {
    let snapshot: ChatSessionSnapshot?
    let isFocused: Bool
    let onStop: () -> Void
    let onClose: () -> Void
    var paneID: PaneID?
    var projectId: String?
    var onOpen: ((String) -> Void)?
    var onFind: (() -> Void)?
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var title: Text {
        let title = snapshot?.conversation.title ?? ""
        return title.isEmpty ? Text("chat.untitled") : Text(verbatim: title)
    }

    private var findsByKey: Bool { isFocused && !environment.blocksWebShortcuts }

    var body: some View {
        HStack(spacing: metrics.space(.s)) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textTertiary])
            title
                .font(metrics.font(.footnote).weight(.medium))
                .foregroundStyle(theme[isFocused ? .textPrimary : .textSecondary])
                .lineLimit(1)
            if let agent = snapshot?.conversation.agent {
                Text(verbatim: agent == .codex ? "Codex" : "Claude")
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textTertiary])
            }
            Spacer(minLength: 0)
            if let paneID, let onOpen {
                ChatPaneMenus(conversation: snapshot?.conversation, busy: snapshot?.live.busy ?? false,
                              paneID: paneID, projectId: projectId, onOpen: onOpen)
            }
            if snapshot?.live.busy == true {
                Button("chat.stop", action: onStop)
                    .accessibilityIdentifier("chat.stop")
            }
            if let onFind {
                Button(action: onFind) { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(findsByKey ? KeyboardShortcut("f", modifiers: .command) : nil)
                    .help(Text("chat.find.open"))
                    .accessibilityLabel(Text("chat.find.open"))
                    .accessibilityIdentifier("chat.find.open")
            }
            Button(action: onClose) { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .help(Text("chat.close"))
                .accessibilityLabel(Text("chat.close"))
                .accessibilityIdentifier("chat.close")
        }
        .padding(.horizontal, metrics.space(.m))
        .padding(.vertical, metrics.space(.s))
    }
}
