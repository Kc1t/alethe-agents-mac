import AletheChat
import AletheDesign
import SwiftUI

struct ChatComposerView: View {
    let busy: Bool
    let error: String?
    let onSend: (String, [ChatAttachment]) -> Void
    let onStop: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var text = ""

    private var canSend: Bool { !busy && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            if let error {
                Text(verbatim: error)
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textSecondary])
                    .accessibilityIdentifier("chat.error")
            }
            HStack(alignment: .bottom, spacing: metrics.space(.s)) {
                TextField("chat.composer.placeholder", text: $text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...8)
                    .onSubmit(send)
                    .accessibilityIdentifier("chat.composer")
                if busy {
                    Button("chat.stop", action: onStop)
                } else {
                    Button("chat.send", action: send)
                        .disabled(!canSend)
                        .keyboardShortcut(.return, modifiers: .command)
                        .accessibilityIdentifier("chat.send")
                }
            }
        }
        .padding(metrics.space(.m))
    }

    private func send() {
        guard canSend else { return }
        onSend(text, [])
        text = ""
    }
}
