import AletheChat
import AletheModel
import SwiftUI

struct ChatFindKey: Equatable {
    var query: String
    var conversation: String
    var messages: Int
    var busy: Bool
}

struct ChatFindThread: View {
    private static let debounce = Duration.milliseconds(150)

    let snapshot: ChatSessionSnapshot
    let project: Project
    @Binding var finding: Bool
    let focusRequest: Int
    @Environment(AppEnvironment.self) private var environment
    @State private var progress = ChatFindProgress()
    @State private var matches: [ChatFindMatch] = []

    private var key: ChatFindKey {
        ChatFindKey(query: progress.query, conversation: snapshot.conversation.id,
                    messages: snapshot.conversation.messages.count, busy: snapshot.live.busy)
    }

    private var marks: ChatFindMarks? {
        guard finding else { return nil }
        let current = progress.current(count: matches.count).map { matches[$0] }
        return ChatFindMarks(query: progress.query, current: current)
    }

    var body: some View {
        VStack(spacing: 0) {
            if finding {
                ChatFindBar(progress: $progress, matchTotal: matches.count, focusRequest: focusRequest, onClose: close)
                ChatRule()
            }
            ChatThreadView(snapshot: snapshot, find: marks)
                .chatLinks(environment, project: project, cwd: snapshot.conversation.cwd)
        }
        .task(id: finding ? key : nil) { await search() }
    }

    private func close() {
        finding = false
        progress = ChatFindProgress()
    }

    private func search() async {
        guard finding, !progress.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            matches = []
            return
        }
        guard (try? await Task.sleep(for: Self.debounce)) != nil else { return }
        let messages = snapshot.conversation.messages
        let query = progress.query
        let found = await Task.detached { ChatFind.matches(in: messages, query: query) }.value
        guard !Task.isCancelled else { return }
        matches = found
    }
}
