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
    private static let space = "chat.thread"

    let snapshot: ChatSessionSnapshot
    var find: ChatFindMarks?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var follow = ChatScrollFollow()
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var tracker = ChatOutlineTracker()

    private var messages: [ChatMessage] { snapshot.conversation.messages }

    private var lastPrompt: String? { messages.last { $0.role == "user" }?.id }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollViewReader { proxy in
                scroller
                    .onChange(of: find?.current) { reveal(proxy) }
            }
            if follow.away {
                Button("chat.jumpToLatest", systemImage: "arrow.down", action: jump)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .padding(metrics.space(.m))
                    .accessibilityIdentifier("chat.jumpToLatest")
            }
        }
    }

    private var scroller: some View {
        ScrollView {
            thread.padding(metrics.space(.l))
        }
        .coordinateSpace(.named(Self.space))
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom)
        .onScrollGeometryChange(for: ChatScrollGeometry.self, of: ChatScrollGeometry.init, action: scrolled)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tracker.height = $0 }
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in follow.hold() }
            .onEnded { _ in follow.release() })
        .onChange(of: lastPrompt) { jump() }
        .onChange(of: snapshot.conversation.id) {
            tracker.reset()
            jump()
        }
        .environment(\.markdownChatImages, true)
        .overlay(alignment: .trailing) {
            ChatOutlineHost(messages: messages, tracker: tracker) {
                follow.wheel(deltaY: -1)
                position.scrollTo(id: $0, anchor: .top)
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
                    .environment(\.markdownFind, find?.scoped(to: message.id))
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).minY } action: {
                        if message.role == "user" { tracker.record(message.id, top: $0) }
                    }
            }
        }
        .scrollTargetLayout()
    }

    private func reveal(_ proxy: ScrollViewProxy) {
        guard let target = find?.current?.messageId else { return }
        follow.wheel(deltaY: -1)
        position.scrollTo(id: target, anchor: .center)
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            proxy.scrollTo(ChatFindMarks.anchor, anchor: .center)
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
