import AletheChat
import AletheDesign
import SwiftUI

struct ChatScrollGeometry: Equatable {
    var top: Double
    var distance: Double
    var height: Double
    var room: Double

    init(_ geometry: ScrollGeometry) {
        top = geometry.contentOffset.y
        height = geometry.contentSize.height
        room = geometry.containerSize.height
        distance = geometry.contentSize.height - geometry.contentOffset.y - geometry.containerSize.height
    }
}

struct ChatThreadView: View {
    private static let space = "chat.thread"
    private static let eagerBlocks = 150

    let snapshot: ChatSessionSnapshot
    var find: ChatFindMarks?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatWidth) private var width
    @State private var follow = ChatScrollFollow()
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var tracker = ChatOutlineTracker()
    @State private var lazy: Bool

    init(snapshot: ChatSessionSnapshot, find: ChatFindMarks? = nil) {
        self.snapshot = snapshot
        self.find = find
        _lazy = State(initialValue: Self.isLong(snapshot.conversation.messages))
    }

    private static func isLong(_ messages: [ChatMessage]) -> Bool {
        var blocks = 0
        for message in messages {
            if case .assistant(let reply) = message { blocks += reply.blocks.count } else { blocks += 1 }
            if blocks > eagerBlocks { return true }
        }
        return false
    }

    private var messages: [ChatMessage] { snapshot.conversation.messages }

    private var lastPrompt: String? { messages.last { $0.role == "user" }?.id }

    var body: some View {
        ZStack(alignment: .bottom) {
            if isFresh { ChatGreetingView(agent: snapshot.conversation.agent) }
            ScrollViewReader { proxy in
                scroller
                    .onChange(of: find?.current) { reveal(proxy) }
            }
            if follow.away { jumpButton }
        }
    }

    private var isFresh: Bool {
        let conversation = snapshot.conversation
        return messages.isEmpty && conversation.handoff == nil && conversation.sessionId == nil && !snapshot.live.busy
    }

    private var jumpButton: some View {
        Button(action: jump) {
            HStack(spacing: metrics.size(6)) {
                WebIcon("arrow.down").webProfileSized(14)
                if snapshot.live.busy { AletheActivitySpinner(.fgMuted) }
            }
        }
            .buttonStyle(ChatJumpStyle())
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, metrics.size(16))
            .padding(.bottom, metrics.size(12))
            .help(Text("chat.jumpToLatest"))
            .accessibilityLabel(Text("chat.jumpToLatest"))
            .accessibilityIdentifier("chat.jumpToLatest")
    }

    private var narrow: Bool { width < metrics.size(ChatLayout.narrow) }

    private var scroller: some View {
        ScrollView {
            thread
                .padding(.horizontal, metrics.size(narrow ? 16 : 28))
                .padding(.top, metrics.size(narrow ? 20 : 28))
                .padding(.bottom, metrics.size(narrow ? 16 : 24))
                .frame(maxWidth: metrics.size(ChatLayout.column))
                .frame(maxWidth: .infinity)
        }
        .webScrollStyle()
        .coordinateSpace(.named(Self.space))
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom)
        .onScrollGeometryChange(for: ChatScrollGeometry.self, of: ChatScrollGeometry.init, action: scrolled)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tracker.height = $0 }
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in follow.hold() }
            .onEnded { _ in follow.release() })
        .onChange(of: lastPrompt) { jump() }
        .onChange(of: width) { if follow.followsGrowth { jump() } }
        .onChange(of: snapshot.conversation.id) {
            lazy = Self.isLong(messages)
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

    @ViewBuilder private var thread: some View {
        let spacing = metrics.size(narrow ? 18 : 22)
        if lazy {
            LazyVStack(alignment: .leading, spacing: spacing) { handoff; rows }.scrollTargetLayout()
        } else {
            VStack(alignment: .leading, spacing: spacing) { handoff; rows }.scrollTargetLayout()
        }
    }

    @ViewBuilder private var handoff: some View {
        if let handoff = snapshot.conversation.handoff { ChatHandoffNote(handoff: handoff) }
    }

    private var rows: some View {
        ForEach(messages) { message in
            ChatMessageView(message: message, agent: snapshot.conversation.agent,
                            model: snapshot.conversation.resolvedModel ?? snapshot.conversation.model,
                            live: message.id == messages.last?.id ? snapshot.live : nil,
                            allowsRewind: ChatRewind.allows(snapshot.conversation, at: message.id,
                                                            busy: snapshot.live.busy))
                .environment(\.markdownFind, find?.scoped(to: message.id))
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).minY } action: {
                    if message.role == "user" { tracker.record(message.id, top: $0) }
                }
        }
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
        let grew = new.height > old.height && new.top >= old.top
        let resized = new.room != old.room || new.height < old.height
        if grew || resized, follow.followsGrowth {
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
