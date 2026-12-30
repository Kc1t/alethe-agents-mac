import AletheChat
import AletheDesign
import SwiftUI

struct ChatTodosCard: View {
    let todos: [ChatTodo]
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var open = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { open.toggle() } label: { head }.buttonStyle(.plain)
            if open {
                ChatClippedScroll(limit: 180) {
                    VStack(alignment: .leading, spacing: metrics.size(4)) {
                        ForEach(Array(todos.enumerated()), id: \.offset) { _, todo in row(todo) }
                    }
                }
                .padding(.leading, metrics.size(32))
                .padding(.trailing, metrics.size(12))
                .padding(.bottom, metrics.size(10))
            }
        }
        .modifier(ChatCard())
    }

    private var head: some View {
        HStack(spacing: metrics.size(8)) {
            WebIcon("checklist").webProfileSized(13)
            Text("chat.todos.title").fontWeight(.medium).foregroundStyle(theme[.fg])
            Text(verbatim: "\(todos.filter { $0.status == .completed }.count)/\(todos.count)")
                .font(metrics.monoFont(size: 11))
                .foregroundStyle(theme[.fgFaint])
            if !open, let current = todos.first(where: { $0.status == .inProgress }) {
                Text(verbatim: current.text).lineLimit(1)
            }
            Spacer(minLength: 0)
            WebIcon("chevron.right").webProfileSized(12).rotationEffect(.degrees(open ? 90 : 0))
        }
        .font(metrics.font(size: 12))
        .foregroundStyle(theme[.fgMuted])
        .padding(.horizontal, metrics.size(12))
        .padding(.vertical, metrics.size(7))
        .contentShape(Rectangle())
    }

    private func row(_ todo: ChatTodo) -> some View {
        HStack(alignment: .top, spacing: metrics.size(8)) {
            Group {
                if todo.status == .completed {
                    WebIcon("checkmark").webProfileSized(12).foregroundStyle(theme[.statusWorking])
                } else if todo.status == .inProgress {
                    AletheActivitySpinner(.fg)
                } else {
                    Circle().strokeBorder(theme[.fgMuted], lineWidth: metrics.size(1))
                        .frame(width: metrics.size(10), height: metrics.size(10))
                }
            }
            .frame(width: metrics.size(14), height: metrics.size(16))
            Text(verbatim: todo.text)
                .font(metrics.font(size: 12.5, weight: todo.status == .inProgress ? .medium : .regular))
                .strikethrough(todo.status == .completed)
                .foregroundStyle(theme[todo.status == .completed ? .fgFaint
                    : todo.status == .inProgress ? .fg : .fgMuted])
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
