import AletheChat
import AletheDesign
import SwiftUI

struct ChatScrollGeometry: Equatable {
    var top: Double
    var distance: Double
    var height: Double

    init(_ geometry: ScrollGeometry) {
        top = geometry.contentOffset.y
        height = geometry.contentSize.height
        distance = geometry.contentSize.height - geometry.contentOffset.y - geometry.containerSize.height
    }
}

struct ChatThreadView: View {
    let snapshot: ChatSessionSnapshot
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var follow = ChatScrollFollow()
    @State private var position = ScrollPosition(edge: .bottom)

    private var messages: [ChatMessage] { snapshot.conversation.messages }

    private var lastPrompt: String? { messages.last { $0.role == "user" }?.id }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                thread.padding(metrics.space(.l))
            }
            .scrollPosition($position)
            .defaultScrollAnchor(.bottom)
            .onScrollGeometryChange(for: ChatScrollGeometry.self, of: ChatScrollGeometry.init, action: scrolled)
            .simultaneousGesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in follow.hold() }
                .onEnded { _ in follow.release() })
            .onChange(of: lastPrompt) { jump() }
            .onChange(of: snapshot.conversation.id) { jump() }
            if follow.away {
                Button("chat.jumpToLatest", systemImage: "arrow.down", action: jump)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .padding(metrics.space(.m))
                    .accessibilityIdentifier("chat.jumpToLatest")
            }
        }
    }

    private var thread: some View {
        LazyVStack(alignment: .leading, spacing: metrics.space(.l)) {
            if messages.isEmpty {
                ChatGreetingView(agent: snapshot.conversation.agent)
            }
            ForEach(messages) { message in
                ChatMessageView(message: message, live: message.id == messages.last?.id ? snapshot.live : nil)
            }
        }
    }

    private func scrolled(_ old: ChatScrollGeometry, _ new: ChatScrollGeometry) {
        if new.height > old.height, new.top >= old.top, follow.followsGrowth {
            position.scrollTo(edge: .bottom)
            return
        }
        follow.scrolled(top: new.top, distanceFromBottom: new.distance)
    }

    private func jump() {
        follow.jump()
        position.scrollTo(edge: .bottom)
    }
}

struct ChatGreetingView: View {
    let agent: ChatAgent
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(spacing: metrics.space(.s)) {
            Text("chat.empty.title")
                .font(metrics.font(.title3).weight(.medium))
                .foregroundStyle(theme[.textPrimary])
            Text(agent == .codex ? "chat.empty.subtitle.codex" : "chat.empty.subtitle.claude")
                .font(metrics.font(.footnote))
                .foregroundStyle(theme[.textSecondary])
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, metrics.space(.huge))
    }
}
