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
    var find: ChatFindFocus?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var follow = ChatScrollFollow()
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var visible: [String] = []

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
            .onScrollTargetVisibilityChange(idType: String.self, threshold: 0.01) { visible = $0 }
            .onChange(of: lastPrompt) { jump() }
            .onChange(of: snapshot.conversation.id) { jump() }
            .onChange(of: find) { reveal() }
            .environment(\.markdownHighlight, find?.query ?? "")
            .environment(\.markdownChatImages, true)
            .overlay(alignment: .trailing) { outline }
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
        .scrollTargetLayout()
    }

    @ViewBuilder
    private var outline: some View {
        let items = ChatOutline.items(messages)
        if ChatOutline.shows(items) {
            GeometryReader { geometry in
                ChatOutlineView(items: items, active: ChatOutline.active(items, messages: messages, visible: visible)) {
                    follow.wheel(deltaY: -1)
                    position.scrollTo(id: $0, anchor: .top)
                }
                .frame(maxHeight: geometry.size.height * 0.8)
                .clipped()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            }
        }
    }

    private func reveal() {
        guard let target = find?.messageId else { return }
        follow.wheel(deltaY: -1)
        position.scrollTo(id: target, anchor: .center)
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
