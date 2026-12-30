import AletheChat
import AletheDesign
import AletheDocuments
import SwiftUI

struct ChatMessageView: View {
    let message: ChatMessage
    let agent: ChatAgent
    let model: String
    let live: ChatLive?
    var allowsRewind = false

    var body: some View {
        if case .user(let prompt) = message, let shell = prompt.shell {
            ChatShellMessageView(message: prompt, shell: shell, running: live?.busy == true)
        } else if case .user(let prompt) = message {
            ChatUserBubble(message: prompt, allowsRewind: allowsRewind)
        } else if case .assistant(let reply) = message {
            ChatAssistantView(reply: reply, agent: agent, model: model, isLast: live != nil,
                              live: reply.endedAt == nil && live?.busy == true ? live : nil)
        }
    }
}

struct ChatUserBubble: View {
    let message: ChatUserMessage
    let allowsRewind: Bool
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatWidth) private var width
    @Environment(\.chatActions) private var actions
    @State private var hovering = false

    private var shape: UnevenRoundedRectangle {
        let round = metrics.size(14)
        return UnevenRoundedRectangle(topLeadingRadius: round, bottomLeadingRadius: round,
                                      bottomTrailingRadius: metrics.size(4), topTrailingRadius: round)
    }

    private var limit: CGFloat {
        let narrow = width < metrics.size(ChatLayout.narrow)
        let side = metrics.size(narrow ? 32 : 56)
        return max(metrics.size(120), (min(width, metrics.size(ChatLayout.column)) - side) * (narrow ? 0.9 : 0.78))
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: metrics.size(6)) {
            if let attachments = message.attachments, !attachments.isEmpty {
                FlowLayout(spacing: metrics.size(8), lineSpacing: metrics.size(8)) {
                    ForEach(attachments, id: \.path) { ChatAttachmentChip(attachment: $0) }
                }
            }
            MarkedText(AttributedString.linked(message.text))
                .font(metrics.font(size: 14))
                .lineSpacing(metrics.size(5))
                .foregroundStyle(theme[.fg])
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, metrics.size(14))
                .padding(.vertical, metrics.size(10))
                .background(theme[.panel], in: shape)
                .frame(maxWidth: limit, alignment: .trailing)
            ChatVideoEmbeds(text: message.text)
            foot
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .webContextMenu {
            SidebarMenuButton("chat.copyPrompt", symbol: "doc.on.doc") { copyToPasteboard(message.text) }
            if let edit = actions.edit {
                SidebarMenuButton("chat.editPrompt", symbol: "pencil") { edit(message.text) }
            }
        }
    }

    private var foot: some View {
        HStack(spacing: metrics.size(6)) {
            HStack(spacing: metrics.size(2)) {
                if let rewind = actions.rewind, allowsRewind {
                    Button { rewind(message.id) } label: {
                        WebIcon("arrow.uturn.backward", lucide: "undo-2").webProfileSized(12)
                    }
                    .buttonStyle(ChatIconButtonStyle(width: 24, height: 22, radius: 5))
                    .help(Text("chat.rewind"))
                    .accessibilityLabel(Text("chat.rewind"))
                    .accessibilityIdentifier("chat.rewind")
                }
                ChatCopyButton(text: message.text, label: "chat.copyPrompt")
                if let edit = actions.edit {
                    Button { edit(message.text) } label: { WebIcon("pencil").webProfileSized(12) }
                        .buttonStyle(ChatIconButtonStyle(width: 24, height: 22, radius: 5))
                        .help(Text("chat.editPrompt"))
                        .accessibilityLabel(Text("chat.editPrompt"))
                }
            }
            .opacity(hovering ? 1 : 0)
            Text(verbatim: ChatText.stamp(message.at))
                .font(metrics.monoFont(size: 10.5))
                .foregroundStyle(theme[.textQuaternary])
        }
    }
}

@MainActor func copyToPasteboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

struct ChatAssistantView: View {
    let reply: ChatAssistantMessage
    let agent: ChatAgent
    let model: String
    let isLast: Bool
    let live: ChatLive?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatActions) private var actions

    private var label: String { ChatFormat.modelLabel(reply.model ?? model) }

    private var toolsSettled: Bool {
        reply.blocks.allSatisfy { block in
            guard case .tool(let tool) = block else { return true }
            return tool.endedAt != nil
        }
    }

    private var fullText: String {
        reply.blocks.compactMap { block in
            guard case .text(let text) = block else { return nil }
            return text.text
        }.joined(separator: "\n\n")
    }

    var body: some View {
        let fold = ChatOrchestration.fold(reply.blocks)
        VStack(alignment: .leading, spacing: metrics.size(10)) {
            head
            ForEach(Array(ChatSegment.split(reply.blocks, fold: fold).enumerated()), id: \.offset) { _, segment in
                if case .steps(let blocks) = segment {
                    ChatStepsCard(blocks: blocks)
                } else if case .single(let block) = segment {
                    ChatBlockView(block: block)
                } else if case .notice(let notice) = segment {
                    ChatNoticeLine(notice: notice)
                }
            }
            if let live {
                ChatLiveView(live: live, toolsSettled: toolsSettled)
            } else {
                ChatOffers(blocks: reply.blocks)
            }
            if let error = reply.error { errorBox(error) }
            if reply.endedAt != nil { foot }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.chatOrchestrationFold, fold)
        .webContextMenu {
            if !fullText.isEmpty {
                SidebarMenuButton("chat.copyReply", symbol: "doc.on.doc") { copyToPasteboard(fullText) }
            }
            if isLast, let retry = actions.retry {
                SidebarMenuButton("chat.retry", symbol: "arrow.counterclockwise") { retry() }
            }
        }
    }

    private var head: some View {
        HStack(spacing: metrics.size(8)) {
            AgentLogo(agent: agent.rawValue, size: 18)
            Text(verbatim: ChatText.name(agent))
                .font(metrics.font(size: 12, weight: .semibold))
                .foregroundStyle(theme[.fg])
            if !label.isEmpty {
                Text(verbatim: label).font(metrics.monoFont(size: 11)).foregroundStyle(theme[.fgFaint])
            }
        }
    }

    private func errorBox(_ error: String) -> some View {
        HStack(spacing: metrics.size(10)) {
            Text(verbatim: ChatErrorText.text(error, agent: agent))
                .font(metrics.monoFont(size: 12))
                .foregroundStyle(theme[.statusOffline])
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if ChatFailure.needsSignIn(error), let signIn = actions.signIn {
                Button(action: signIn) {
                    HStack(spacing: metrics.size(5)) {
                        WebIcon("person.badge.key", lucide: "log-in").webProfileSized(12)
                        Text(verbatim: format("chat.signIn", ChatText.name(agent)))
                    }
                }
                .buttonStyle(ChatSignInStyle())
                .accessibilityIdentifier("chat.signIn")
            }
        }
            .padding(.horizontal, metrics.size(12))
            .padding(.vertical, metrics.size(8))
            .modifier(ChatCard(radius: metrics.radius(.md), stroke: .statusOfflineSoft))
    }

    private var foot: some View {
        HStack(spacing: metrics.size(2)) {
            let style = ChatIconButtonStyle(width: 26, height: 24, radius: 5)
            if !fullText.isEmpty { ChatCopyButton(text: fullText, label: "chat.copyReply", size: 13, style: style) }
            if isLast, let retry = actions.retry {
                Button(action: retry) { WebIcon("arrow.counterclockwise").webProfileSized(13) }
                    .buttonStyle(style)
                    .help(Text("chat.retry"))
                    .accessibilityLabel(Text("chat.retry"))
            }
            Text(verbatim: details)
                .font(metrics.monoFont(size: 10.5))
                .foregroundStyle(theme[.fgFaint])
                .padding(.leading, metrics.size(6))
        }
    }

    private var details: String {
        [
            reply.interrupted == true ? String(localized: "chat.stopped") : nil,
            label.isEmpty ? nil : label,
            reply.durationMs.map(ChatText.seconds),
            reply.tokens.map { format("chat.tokens", ChatText.tokens($0)) },
        ].compactMap(\.self).joined(separator: " · ")
    }
}
