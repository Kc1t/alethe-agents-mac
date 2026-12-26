import AletheChat
import AletheDesign
import AppKit
import SwiftUI

struct ChatFindFocus: Equatable {
    var query: String
    var messageId: String?
    var index: Int?
}

struct ChatFindBar: View {
    @Binding var progress: ChatFindProgress
    let matches: [String]
    let onClose: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @FocusState private var focused: Bool

    private var current: Int? { progress.current(in: matches) }

    private var label: String {
        guard !progress.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        guard let current else { return String(localized: "chat.find.none") }
        return String(format: String(localized: "chat.find.count"), current + 1, matches.count)
    }

    var body: some View {
        HStack(spacing: metrics.space(.s)) {
            Image(systemName: "magnifyingglass")
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textTertiary])
            TextField("chat.find.placeholder", text: Binding(get: { progress.query }, set: { progress.search($0) }))
                .textFieldStyle(.plain)
                .font(metrics.font(.footnote))
                .focused($focused)
                .onSubmit { step(NSEvent.modifierFlags.contains(.shift) ? -1 : 1) }
                .onKeyPress(.escape) {
                    onClose()
                    return .handled
                }
                .accessibilityLabel(Text("chat.find.placeholder"))
                .accessibilityIdentifier("chat.find.field")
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.find")
    }

    private func button(_ symbol: String, help: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(.borderless)
            .disabled(matches.isEmpty)
            .help(Text(help))
            .accessibilityLabel(Text(help))
    }

    private func step(_ delta: Int) {
        progress.step(delta, in: matches)
    }
}

extension EnvironmentValues {
    @Entry var markdownHighlight = ""
    @Entry var markdownChatImages = false
    @Entry var chatFolder = ""
}

extension AttributedString {
    func highlighting(_ query: String, in color: Color) -> AttributedString {
        let ranges = ChatFind.ranges(of: query, in: self)
        guard !ranges.isEmpty else { return self }
        var marked = self
        for range in ranges { marked[range].backgroundColor = color }
        return marked
    }

    static func linked(_ text: String) -> AttributedString {
        ChatMedia.splitLinks(text).reduce(into: AttributedString()) { result, part in
            var piece = AttributedString(part.text)
            piece.link = part.link
            result += piece
        }
    }
}
