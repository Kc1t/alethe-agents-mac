import AletheDesign
import SwiftUI

struct ChatBareButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

struct ChatSendButton: View {
    enum Kind { case send, stop, queue }

    let kind: Kind
    let action: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    private var label: LocalizedStringKey {
        if kind == .stop { return "chat.stop" }
        return kind == .queue ? "chat.queue.add" : "chat.send"
    }

    private var tones: (fill: ThemeToken, content: ThemeToken) {
        if kind == .stop { return (.panelHover, .fg) }
        return isEnabled ? (.fg, .bg) : (.panel, .textQuaternary)
    }

    var body: some View {
        Button(action: action) {
            symbol
                .foregroundStyle(theme[tones.content])
                .frame(width: metrics.size(30), height: metrics.size(30))
                .background(theme[tones.fill], in: RoundedRectangle(cornerRadius: metrics.size(8)))
                .contentShape(Rectangle())
        }
        .buttonStyle(ChatBareButtonStyle())
        .opacity(hovering && isEnabled && kind != .stop ? 0.88 : 1)
        .padding(.leading, metrics.size(4))
        .onHover { hovering = $0 }
        .help(Text(label))
        .accessibilityLabel(Text(label))
    }

    @ViewBuilder private var symbol: some View {
        if kind == .stop {
            RoundedRectangle(cornerRadius: metrics.size(2))
                .frame(width: metrics.size(10), height: metrics.size(10))
        } else if kind == .queue {
            WebIcon("text.badge.plus", lucide: "list-plus").webProfileSized(15)
        } else {
            WebIcon("arrow.up").webProfileSized(15)
        }
    }
}
