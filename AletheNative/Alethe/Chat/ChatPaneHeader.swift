import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

struct ChatPaneHeader: View {
    let snapshot: ChatSessionSnapshot?
    let isFocused: Bool
    let onClose: () -> Void
    let paneID: PaneID
    let project: Project
    let actions: ChatPaneActions
    let onOpen: (String) -> Void
    let onNew: () -> Void
    let onDrag: (CGSize?) -> Void
    let historyRequest: Int
    let finding: Bool
    var onFind: (() -> Void)?
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatWidth) private var width
    @State private var gripping = false

    private var conversation: ChatConversation? { snapshot?.conversation }
    private var busy: Bool { snapshot?.live.busy ?? false }
    private var hasMessages: Bool { conversation?.messages.isEmpty == false }
    private var folder: String { actions.folder }
    private var roomy: Bool { width > metrics.size(ChatLayout.tight) }

    private var title: Text {
        let title = conversation?.title ?? ""
        return title.isEmpty ? Text("chat.untitled") : Text(verbatim: title)
    }

    var body: some View {
        HStack(spacing: metrics.size(10)) {
            grip
            if let conversation { AgentLogo(agent: conversation.agent.rawValue, size: 16) }
            title
                .font(metrics.font(size: 13.5, weight: .semibold))
                .foregroundStyle(theme[.fg])
                .lineLimit(1)
                .truncationMode(.tail)
                .onTapGesture(count: 2) {
                    if let conversation { ChatPaneMenus.rename(conversation, environment: environment) }
                }
                .help(Text(verbatim: conversation?.title ?? ""))
            Spacer(minLength: 0)
            buttons
        }
        .padding(.horizontal, metrics.size(14))
        .frame(height: metrics.size(48))
        .background(theme[.bg])
        .overlay(alignment: .bottom) {
            if isFocused { theme[.borderStrong].frame(height: metrics.size(1)) }
        }
        .contentShape(Rectangle())
        .webContextMenu {
            ChatPaneMenuItems(conversation: conversation, busy: busy, paneID: paneID, project: project, onFind: onFind)
        }
    }

    private var grip: some View {
        WebIcon("circle.grid.2x3.fill").webProfileSized(12)
            .foregroundStyle(theme[gripping ? .fg : .fgFaint])
            .frame(width: metrics.size(14), height: metrics.size(24))
            .contentShape(Rectangle())
            .onHover { gripping = $0 }
            .gesture(DragGesture(minimumDistance: metrics.size(4), coordinateSpace: .global)
                .onChanged { onDrag($0.translation) }.onEnded { _ in onDrag(nil) })
            .help(Text("chat.movePane"))
            .accessibilityHidden(true)
    }

    private var buttons: some View {
        HStack(spacing: metrics.size(2)) {
            ChatHistoryButton(paneID: paneID, current: conversation?.id ?? "", projectId: project.id.rawValue,
                              request: historyRequest, onNew: onNew, onOpen: onOpen)
            expandButton
            if let conversation, hasMessages { continueButton(conversation) }
            if let onFind, hasMessages {
                action("magnifyingglass", "chat.find.open", id: "chat.find.open", active: finding, perform: onFind)
                    .keyboardShortcut(isFocused && !environment.blocksWebShortcuts
                        ? KeyboardShortcut("f", modifiers: .command) : nil)
            }
            if let conversation, hasMessages { exportButton(conversation) }
            if roomy {
                Button { OpenInActions.vsCode(folder, launchers: environment.launchers) } label: {
                    if let image = AgentLogo.menuImage(named: "BrandLogo-vscode", side: metrics.size(14)) {
                        Image(nsImage: image)
                    }
                }
                .buttonStyle(ChatIconButtonStyle())
                .help(Text("chat.slash.code"))
                .accessibilityLabel(Text("chat.slash.code"))
                Button(action: actions.quickShell) { AgentLogo(agent: "shell", size: 14) }
                    .buttonStyle(ChatIconButtonStyle())
                    .help(Text("chat.quickShellTitle"))
                    .accessibilityLabel(Text("chat.quickShellTitle"))
                    .accessibilityIdentifier("chat.quickShell")
                if let conversation, conversation.sessionId != nil { terminalButton(conversation) }
            }
            WebMenu(content: {
                ChatPaneMenuItems(conversation: conversation, busy: busy, paneID: paneID, project: project,
                                  onFind: onFind)
            }, label: { ChatIconLabel(symbol: "ellipsis") }, trailing: true)
                .fixedSize()
                .help(Text("chat.more.title"))
                .accessibilityLabel(Text("chat.more.title"))
                .accessibilityIdentifier("chat.more")
        }
        .fixedSize()
    }

    @ViewBuilder private func continueButton(_ conversation: ChatConversation) -> some View {
        if roomy {
            let other = ChatConversationMoves.otherAgent(than: conversation.agent)
            Button {
                ChatTerminalActions.continueIn(other, from: conversation, pane: paneID, environment: environment)
            } label: { WebIcon("arrow.left.arrow.right").webProfileSized(14) }
                .buttonStyle(ChatIconButtonStyle())
                .disabled(busy)
                .help(Text(verbatim: format("chat.more.continueIn", ChatText.name(other))))
                .accessibilityLabel(Text(verbatim: format("chat.more.continueIn", ChatText.name(other))))
        }
    }

    @ViewBuilder private func exportButton(_ conversation: ChatConversation) -> some View {
        if roomy {
            action("square.and.arrow.down", "chat.more.export", id: "chat.export") {
                ChatTerminalActions.export(conversation)
            }
        }
    }

    private func terminalButton(_ conversation: ChatConversation) -> some View {
        let homeless = conversation.projectId == nil
        return action("terminal", homeless ? "chat.openInTerminalNoProject" : "chat.more.openInTerminal",
                      id: "chat.openInTerminal") { actions.openInTerminal() }
            .disabled(busy || homeless)
    }

    @ViewBuilder private var expandButton: some View {
        ChatExpandButton(paneID: paneID, isFocused: isFocused)
    }

    private func action(_ symbol: String, _ label: LocalizedStringKey, id: String, active: Bool = false,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) { WebIcon(symbol).webProfileSized(14) }
            .buttonStyle(ChatIconButtonStyle(active: active))
            .help(Text(label))
            .accessibilityLabel(Text(label))
            .accessibilityIdentifier(id)
    }
}

struct ChatIconLabel: View {
    let symbol: String
    var active = false
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false

    var body: some View {
        WebIcon(symbol).webProfileSized(14)
            .foregroundStyle(theme[hovering || active ? .fg : .fgFaint])
            .frame(width: metrics.size(28), height: metrics.size(28))
            .background(theme[.panelHover].opacity(hovering ? 1 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.size(6)))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

private struct ChatExpandButton: View {
    let paneID: PaneID
    let isFocused: Bool
    @AppStorage(AppEnvironment.expandFocusedPaneKey) private var expandsFocusedPane = false
    @Environment(AppEnvironment.self) private var environment

    private var isExpanded: Bool { expandsFocusedPane && isFocused }

    var body: some View {
        if environment.canExpandFocusedPane, !expandsFocusedPane || isFocused {
            let label: LocalizedStringKey = isExpanded ? "pane.web.stopExpanding" : "pane.web.expandInGrid"
            Button {
                if !isExpanded { environment.workspace?.update { $0.focusWebPane(paneID) } }
                expandsFocusedPane = !isExpanded
            } label: { WebIcon(PaneExpandAction.symbol).webProfileSized(14) }
                .buttonStyle(ChatIconButtonStyle(active: isExpanded))
                .help(Text(label))
                .accessibilityLabel(Text(label))
        }
    }
}
