import AletheChat
import AletheDesign
import SwiftUI

struct ChatFindMarks: Equatable {
    static let anchor = "chat.find.current"

    var query: String
    var current: ChatFindMatch?

    func scoped(to messageId: String) -> ChatFindMarks {
        ChatFindMarks(query: query, current: current?.messageId == messageId ? current : nil)
    }
}

extension EnvironmentValues {
    @Entry var markdownFind: ChatFindMarks?
    @Entry var markdownChatImages = false
    @Entry var markdownChatStyle = false
    @Entry var markdownCaret = false
    @Entry var chatFolder = ""
}

struct MarkedText: View {
    let text: AttributedString
    @Environment(\.markdownFind) private var find
    @Environment(\.markdownChatStyle) private var chatStyle
    @Environment(\.markdownCaret) private var caret
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    init(_ text: AttributedString) {
        self.text = text
    }

    var body: some View {
        let painted = styled.painted(find, theme: theme)
        written(painted.text)
            .background {
                if painted.current { Color.clear.id(ChatFindMarks.anchor) }
            }
    }

    @ViewBuilder private func written(_ text: AttributedString) -> some View {
        if caret {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                Text(text + blinking(at: context.date))
            }
        } else {
            Text(text)
        }
    }

    private func blinking(at date: Date) -> AttributedString {
        let on = metrics.reducesMotion || Int(date.timeIntervalSinceReferenceDate * 2).isMultiple(of: 2)
        var mark = AttributedString("\u{2060}▌")
        mark.foregroundColor = theme[.fg].opacity(on ? 1 : 0)
        return mark
    }

    private var styled: AttributedString {
        guard chatStyle else { return text }
        var styled = text
        for run in text.runs where run.inlinePresentationIntent?.contains(.code) == true {
            styled[run.range].font = metrics.monoFont(size: 12.5)
            styled[run.range].backgroundColor = theme[.bgSunken]
        }
        return styled
    }
}

extension AttributedString {
    func painted(_ find: ChatFindMarks?, theme: Theme) -> (text: AttributedString, current: Bool) {
        guard let find else { return (self, false) }
        let ranges = ChatFind.ranges(of: find.query, in: self)
        guard !ranges.isEmpty else { return (self, false) }
        var marked = self
        for range in ranges { marked[range].backgroundColor = theme[.statusWaitingSoft] }
        guard let current = find.current, ranges.indices.contains(current.occurrence),
              current.piece == String(characters) else { return (marked, false) }
        marked[ranges[current.occurrence]].backgroundColor = theme[.statusWaiting]
        marked[ranges[current.occurrence]].foregroundColor = theme[.bg]
        return (marked, true)
    }

    static func linked(_ text: String) -> AttributedString {
        ChatMedia.splitLinks(text).reduce(into: AttributedString()) { result, part in
            var piece = AttributedString(part.text)
            piece.link = part.link
            result += piece
        }
    }
}
