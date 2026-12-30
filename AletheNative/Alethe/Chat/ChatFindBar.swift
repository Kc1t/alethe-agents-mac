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
        HStack(spacing: metrics.size(4)) {
            WebIcon("magnifyingglass").webProfileSized(13).foregroundStyle(theme[.fgFaint])
            field
            Text(verbatim: label)
                .font(metrics.font(size: 11).monospacedDigit())
                .foregroundStyle(theme[.fgFaint])
                .frame(minWidth: metrics.size(52), alignment: .trailing)
                .accessibilityIdentifier("chat.find.count")
            button("chevron.up", help: "chat.find.previous") { step(-1) }
            button("chevron.down", help: "chat.find.next") { step(1) }
            Button(action: onClose) { WebIcon("xmark").webProfileSized(14) }
                .buttonStyle(ChatIconButtonStyle(width: 24, height: 24, radius: 4))
                .help(Text("chat.find.close"))
                .accessibilityLabel(Text("chat.find.close"))
                .accessibilityIdentifier("chat.find.close")
        }
        .padding(.leading, metrics.size(12))
        .padding(.trailing, metrics.size(8))
        .frame(height: metrics.size(34))
        .background(theme[.bgElevated])
        .onAppear { focused = true }
        .onChange(of: focusRequest) { focused = true }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.find")
    }

    private var field: some View {
        TextField("chat.find.placeholder", text: Binding(get: { progress.query }, set: { progress.search($0) }))
            .textFieldStyle(.plain)
            .font(metrics.font(size: 12))
            .foregroundStyle(theme[.fg])
            .focused($focused)
            .padding(.horizontal, metrics.size(8))
            .frame(height: metrics.size(24))
            .background(theme[.bg], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
            .overlay(RoundedRectangle(cornerRadius: metrics.radius(.sm))
                .strokeBorder(theme[focused ? .borderStrong : .borderSubtle], lineWidth: metrics.size(1)))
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
        Button(action: action) { WebIcon(symbol).webProfileSized(14) }
            .buttonStyle(ChatIconButtonStyle(width: 24, height: 24, radius: 4))
            .disabled(matchTotal == 0)
            .help(Text(help))
            .accessibilityLabel(Text(help))
    }

    private func step(_ delta: Int) {
        progress.step(delta, count: matchTotal)
    }
}
