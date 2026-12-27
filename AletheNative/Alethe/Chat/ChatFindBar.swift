import AletheChat
import AletheDesign
import SwiftUI

struct ChatFindBar: View {
    @Binding var progress: ChatFindProgress
    let matchTotal: Int
    let focusRequest: Int
    let onClose: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @FocusState private var focused: Bool

    private var current: Int? { progress.current(count: matchTotal) }

    private var label: String {
        guard !progress.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        guard let current else { return String(localized: "chat.find.none") }
        return String(format: String(localized: "chat.find.count"), current + 1, matchTotal)
    }

    var body: some View {
        HStack(spacing: metrics.space(.s)) {
            Image(systemName: "magnifyingglass")
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textTertiary])
            field
            Text(verbatim: label)
                .font(metrics.font(.caption).monospacedDigit())
                .foregroundStyle(theme[.textTertiary])
                .accessibilityIdentifier("chat.find.count")
            button("chevron.up", help: "chat.find.previous") { step(-1) }
            button("chevron.down", help: "chat.find.next") { step(1) }
            Button(action: onClose) { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .help(Text("chat.find.close"))
                .accessibilityLabel(Text("chat.find.close"))
                .accessibilityIdentifier("chat.find.close")
        }
        .padding(.horizontal, metrics.space(.m))
        .padding(.vertical, metrics.space(.xs))
        .background(theme[.panel])
        .onAppear { focused = true }
        .onChange(of: focusRequest) { focused = true }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.find")
    }

    private var field: some View {
        TextField("chat.find.placeholder", text: Binding(get: { progress.query }, set: { progress.search($0) }))
            .textFieldStyle(.plain)
            .font(metrics.font(.footnote))
            .focused($focused)
            .onSubmit { step(1) }
            .onKeyPress(.return, phases: .down) { press in
                guard press.modifiers.contains(.shift) else { return .ignored }
                step(-1)
                return .handled
            }
            .onKeyPress(.escape) {
                onClose()
                return .handled
            }
            .accessibilityLabel(Text("chat.find.placeholder"))
            .accessibilityIdentifier("chat.find.field")
    }

    private func button(_ symbol: String, help: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(.borderless)
            .disabled(matchTotal == 0)
            .help(Text(help))
            .accessibilityLabel(Text(help))
    }

    private func step(_ delta: Int) {
        progress.step(delta, count: matchTotal)
    }
}
