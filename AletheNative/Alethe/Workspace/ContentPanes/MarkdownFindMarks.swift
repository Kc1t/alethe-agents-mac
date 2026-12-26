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
    @Entry var markdownFind: ChatFindMarks? = nil
    @Entry var markdownChatImages = false
    @Entry var chatFolder = ""
}

struct MarkedText: View {
    let text: AttributedString
    @Environment(\.markdownFind) private var find
    @Environment(\.theme) private var theme

    init(_ text: AttributedString) {
        self.text = text
    }

    var body: some View {
        let painted = text.painted(find, theme: theme)
        Text(painted.text)
            .background {
                if painted.current { Color.clear.id(ChatFindMarks.anchor) }
            }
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
