import AletheAgents
import AletheChat
import AletheDesign
import AletheGit
import AletheGitControl
import AletheModel
import AppKit
import SwiftUI

struct SidebarFileRow: View {
    let pane: Pane
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var hovering = false

    private var path: String { pane.content.filePath ?? "" }

    private var chat: ChatConversation? {
        pane.content.chatConversationId.flatMap { environment.contentPanes.chats.shown($0) }
    }

    private var working: Bool {
        guard let id = pane.content.chatConversationId,
              let snapshot = environment.contentPanes.chats.snapshots[id] else { return false }
        return snapshot.live.busy && snapshot.approvals.isEmpty
    }

    private var waiting: Bool {
        guard let id = pane.content.chatConversationId else { return false }
        return environment.contentPanes.chats.snapshots[id]?.approvals.isEmpty == false
    }

    private var hidden: Bool { !actions.workspace.document.webPaneIsVisible(pane.id) }

    private var dimmed: Bool { !working && (hidden || pane.isDisabled) }

    private var nameColor: ThemeToken {
        guard metrics.isWebInterface, dimmed else { return .fg }
        return pane.isDisabled ? .textQuaternary : .textTertiary
    }

    private var symbol: String {
        if case .orchestrator = pane.content {
            return "rectangle.3.group"
        } else if case .graphify = pane.content {
            return "point.3.connected.trianglepath.dotted"
        } else if case .web = pane.content {
            return "globe"
        } else if case .diff = pane.content {
            return "plusminus"
        } else if case .image = pane.content {
            return "photo"
        } else if case .video = pane.content {
            return "film"
        } else if pane.content.chatConversationId != nil {
            return "bubble.left.and.bubble.right"
        } else if pane.content.workerJobId != nil {
            return "person.crop.square"
        } else if pane.content.isUnknown {
            return "questionmark.square.dashed"
        } else {
            return "doc.text"
        }
    }

    private var title: Text {
        if case .orchestrator = pane.content {
            return Text("orchestrator.title")
        } else if case .graphify = pane.content {
            return Text("graphify.title")
        } else if case .web(let url, _) = pane.content {
            return Text(verbatim: URL(string: url)?.host ?? url)
        } else if case .diff(let diffPath, _, _) = pane.content {
            return Text(verbatim: diffPath.map { URL(filePath: $0).lastPathComponent } ?? "Diff")
        } else if let conversation = pane.content.chatConversationId {
            let title = environment.contentPanes.chats.title(of: conversation)
            return title.isEmpty ? Text("chat.untitled") : Text(verbatim: title)
        } else if let jobId = pane.content.workerJobId {
            return Text(verbatim: String(format: String(localized: "workerPane.name"), jobId))
        } else if pane.content.isUnknown {
            return Text("pane.unknown.title")
        } else {
            return Text(verbatim: URL(filePath: path).lastPathComponent)
        }
    }

    var body: some View {
        HStack(spacing: metrics.size(9)) {
            icon
            title
                .font(metrics.font(size: 12.5))
                .foregroundStyle(theme[nameColor])
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            SidebarRowEndSlot(active: working || waiting, hovering: hovering) {
                if waiting {
                    Circle().fill(theme[.statusWaiting])
                        .frame(width: metrics.size(7), height: metrics.size(7))
                        .help(Text("chat.waitingApproval"))
                        .accessibilityLabel(Text("chat.waitingApproval"))
                } else if working {
                    AletheSidebarSizeSpinner()
                }
            } action: {
                WebMenu { menu } label: {
                    Label { Text("sidebar.rowMenu") } icon: { WebIcon("ellipsis").webProfileSized(13) }
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .modifier(SidebarMenuAppearance(size: 13))
                .fixedSize()
                .help(Text("sidebar.rowMenu"))
            }
        }
        .contentShape(Rectangle())
        .modifier(SidebarWebRow(kind: .terminal,
            focused: actions.workspace.document.workspace.focusedPaneID == pane.id, project: project.id,
            picked: SidebarPickModel.shared.pick.contains(pane.id)))
        .onHover { hovering = $0 }
        .modifier(SidebarFileClick(web: click, webDouble: { show(individually: true) }, native: selectNative))
        .modifier(SidebarRowKeys { show(individually: false) })
        .modifier(SidebarWebDragSource(payload: SidebarDrag.payload(pane.id), name: path.isEmpty ? project.name : path))
        .help(title)
        .webContextMenu { menu }
        .task(id: pane.content.chatConversationId) {
            if pane.content.chatConversationId != nil { await environment.contentPanes.chats.prepareIndex(environment) }
        }
        .accessibilityIdentifier("sidebar.file.\(pane.id.rawValue)")
    }

    private var menu: some View { SidebarFileMenu(pane: pane, project: project, actions: actions) }

    @ViewBuilder private var icon: some View {
        if metrics.isWebInterface, pane.content.chatConversationId != nil {
            AgentLogo(agent: (chat?.agent ?? .claude).rawValue, size: 12)
                .frame(width: metrics.size(15), height: metrics.size(15), alignment: .topLeading)
                .overlay(alignment: .bottomTrailing) {
                    WebIcon("bubble.left", lucide: "message-square").webProfileSized(8)
                        .foregroundStyle(theme[.fg])
                        .offset(x: metrics.size(1), y: metrics.size(1))
                }
                .saturation(dimmed ? 0 : 1)
                .opacity(dimmed ? 0.6 : 1)
        } else {
            AletheSidebarItemIcon(symbol: symbol).foregroundStyle(theme[.fgMuted])
        }
    }

    private func click() {
        if SidebarPickModel.commandHeld {
            SidebarPickModel.shared.toggle(pane.id)
            return
        }
        SidebarPickModel.shared.clear()
        show(individually: pane.content == .orchestrator)
    }

    private func show(individually: Bool) {
        actions.workspace.update {
            if individually { $0.openWebPane(pane.id) } else { $0.focusWebPane(pane.id) }
        }
        environment.showingHome = false
    }

    private func selectNative() {
        actions.select(.project(project.id))
        actions.workspace.update {
            $0.activateGrid(pane.gridID, in: project.id)
            $0.workspace.focusedPaneID = pane.id
        }
    }
}

private struct SidebarFileClick: ViewModifier {
    let web: () -> Void
    let webDouble: () -> Void
    let native: () -> Void
    @Environment(\.metrics) private var metrics

    func body(content: Content) -> some View {
        if metrics.isWebInterface {
            content.modifier(SidebarWebClick(single: web, double: webDouble))
        } else {
            content.onTapGesture(perform: native)
        }
    }
}
