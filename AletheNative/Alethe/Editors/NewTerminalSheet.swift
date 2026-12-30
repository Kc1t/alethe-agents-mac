import AletheAgents
import AletheDesign
import AletheGit
import AletheIntegrations
import AletheModel
import AppKit
import SwiftUI

struct NewTerminalSheet: View {
    let workspace: WorkspaceModel
    let undoManager: UndoManager?
    let initialProject: ProjectID?
    var targetPane: PaneID?
    var closeOverlay: (() -> Void)?
    @Environment(AppEnvironment.self) var environment
    @Environment(\.dismiss) var dismiss
    @Environment(\.theme) var theme
    @Environment(\.metrics) var metrics

    enum SessionMode: String, Hashable { case terminal, chat, orchestration }

    static let plannerAgents: [AgentKind] = [.claude, .codex]

    @State var mode: SessionMode = .terminal
    @State var orchestrate = false
    @State var withBoard = false
    @State var agent: AgentKind = .claude
    @State var projectID: ProjectID?
    @State var folder = ""
    @State var unrestricted = false
    @State var prompt = ""
    @State var gridChoice = NewTerminalGridChoice(nil)
    @State var model = ""
    @State var models: [String] = []
    @State var modelsLoading = false
    @State var ownWorktree = false
    @State var worktreeMode: WorktreeMode = .gitWorktree
    @State var provisioning = false
    @State var worktreeError: String?
    @State var useRouter9 = false

    var registry: AgentRegistry { environment.agentRegistry }
    var agents: [AgentKind] { registry.enabledKinds(environment.preferences?.document.enabledAgents) }
    var project: Project? { projectID.flatMap { workspace.document.project($0) } }
    var descriptor: AgentDescriptor? { registry.descriptor(for: agent) }
    private var plannerAgents: [AgentKind] { agents.filter(Self.plannerAgents.contains) }
    var canOrchestrate: Bool { targetPane == nil && !plannerAgents.isEmpty }
    var canChat: Bool { metrics.isWebInterface && targetPane == nil && !plannerAgents.isEmpty }
    var chatting: Bool { canChat && mode == .chat }
    var orchestrating: Bool { canOrchestrate && (metrics.isWebInterface ? orchestrate : mode == .orchestration) }
    var orchestrationChoice: Bool? { canOrchestrate && Self.plannerAgents.contains(agent) ? orchestrating : nil }
    var opensBoard: Bool { orchestrating && (withBoard || !metrics.isWebInterface) }
    var modeAgents: [AgentKind] { orchestrating || chatting ? plannerAgents : agents }
    var router9: Router9Controller { environment.router9 }
    var routingAvailable: Bool {
        Router9.routingAvailable(router9.preferences, hasAPIKey: router9.hasAPIKey, hasInstall: router9.hasInstall,
                                 agent: agent)
    }

    @Environment(\.newTerminalModalHeight) private var modalHeight
    @Environment(\.webModalHasExplicitHeight) private var explicitModalHeight
    @State private var webContentHeight: CGFloat = 440
    @State private var advanced = false
    @State var createMore = false
    @FocusState var pathFocused: Bool

    var body: some View {
        Group {
            if metrics.isWebInterface { webBody } else { nativeBody }
        }
    }

    private var cornerRadius: CGFloat { metrics.size(metrics.style == .clean ? 6 : 20) }

    private var webBody: some View {
        VStack(spacing: 0) {
            HStack {
                Text(targetPane == nil ? LocalizedStringKey("newTerminal.web.title") : "newSubTab.title")
                    .font(metrics.font(size: 17, weight: .semibold))
                Spacer()
                Button(action: close) {
                    WebIcon("xmark").webProfileSized(14)
                        .frame(width: metrics.size(26), height: metrics.size(26))
                }
                .buttonStyle(AletheWorkspaceActionStyle())
                .accessibilityLabel(Text("editor.cancel"))
            }
            .padding(.horizontal, metrics.size(22))
            .padding(.top, metrics.size(20))
            .padding(.bottom, metrics.size(2))
            .webModalHeader()
            .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(alignment: .leading, spacing: metrics.size(14)) {
                    if canChat {
                        NewTerminalModeField(mode: $mode).zIndex(5)
                    }
                    if canOrchestrate {
                        NewTerminalOrchestrationField(on: $orchestrate, board: $withBoard).zIndex(4)
                    }
                    webField(orchestrating ? "newTerminal.planner" : "newTerminal.agent") {
                        NewTerminalRowSelect(selection: $agent, options: modeAgents,
                            title: { AgentLabels.name(for: $0.rawValue) }, autofocus: !canChat,
                            icon: agentIcon)
                        .accessibilityIdentifier("newTerminal.agent")
                    }.zIndex(3)
                    VStack(alignment: .leading, spacing: metrics.size(7)) {
                        HStack {
                            Text("newTerminal.folder")
                            Spacer()
                            Button("editor.project.chooseFolder", action: chooseFolder)
                                .buttonStyle(.plain)
                                .font(metrics.font(size: 11))
                        }
                        .font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
                        NewTerminalRowSelect(selection: $folder, options: folderChoices,
                            title: { URL(filePath: $0).lastPathComponent }, detail: { $0 }, side: { path in
                                let parts = path.split(separator: "/")
                                return parts.count > 2 ? "…/" + parts.suffix(2).joined(separator: "/") : path
                            }) { _ in
                            WebIcon("folder").webProfileSized(15)
                        }
                        .accessibilityIdentifier("newTerminal.folder")
                    }.zIndex(2)
                    if orchestrating && !chatting {
                        webField("newTerminal.goal") {
                            TextEditor(text: $prompt)
                                .font(metrics.font(size: 13))
                                .scrollContentBackground(.hidden)
                                .frame(height: metrics.size(64))
                                .padding(metrics.size(11))
                                .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.size(12)))
                                .accessibilityIdentifier("newTerminal.prompt")
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Button { advanced.toggle() } label: {
                            HStack(spacing: metrics.size(6)) {
                                WebIcon(advanced ? "chevron.down" : "chevron.right").webProfileSized(9)
                                Text("newTerminal.web.advanced").font(metrics.font(size: 12))
                                Text(unrestricted ? "newTerminal.unrestricted" : "newTerminal.web.advancedOff")
                                    .font(metrics.font(size: 11))
                                    .foregroundStyle(theme[.fgFaint])
                            }
                        }.buttonStyle(.plain)
                        if advanced {
                            webAdvanced
                                .padding(metrics.size(12))
                                .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.size(14)))
                                .padding(.top, metrics.size(12))
                        }
                    }
                    .foregroundStyle(theme[.fgMuted])
                    .padding(.top, metrics.size(2))
                    if let problem {
                        Text(problem).font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                            .accessibilityIdentifier("editor.problem")
                    }
                }
                .padding(.horizontal, metrics.size(20))
                .padding(.top, metrics.size(14))
                .padding(.bottom, metrics.size(18))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { webContentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: explicitModalHeight ? nil : min(webContentHeight, max(0, modalHeight - metrics.size(125))))
            .frame(maxHeight: explicitModalHeight ? .infinity : nil)
            Rectangle().fill(theme[.border]).frame(height: metrics.size(1))
            HStack(spacing: metrics.size(10)) {
                if !opensBoard && targetPane == nil {
                    Button { createMore.toggle() } label: {
                        HStack(spacing: metrics.size(9)) {
                            Capsule().fill(theme[createMore ? .panelHover : .bgSunken])
                                .frame(width: metrics.size(32), height: metrics.size(18))
                                .overlay(Capsule().strokeBorder(theme[.borderStrong], lineWidth: metrics.size(1)))
                                .overlay(Circle().fill(theme[createMore ? .accent : .fgFaint])
                                    .frame(width: metrics.size(12), height: metrics.size(12))
                                    .offset(x: metrics.size(createMore ? 7 : -7)))
                            Text("newTerminal.web.createMore")
                        }
                    }
                    .buttonStyle(.plain)
                    .font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
                    .accessibilityValue(Text(createMore ? "newTerminal.web.on" : "newTerminal.web.off"))
                    .animation(metrics.reducesMotion ? nil : .easeOut(duration: 0.12), value: createMore)
                }
                Spacer(minLength: 0)
                Button("editor.cancel", action: close).buttonStyle(AletheButtonStyle())
                Button(action: create) {
                    HStack(spacing: metrics.size(9)) {
                        if targetPane != nil {
                            Text("newSubTab.add")
                        } else if orchestrating {
                            Text("newTerminal.createOrchestration")
                        } else if chatting {
                            Text("newTerminal.web.openChat")
                        } else {
                            Text(verbatim: String(format: String(localized: "newTerminal.web.openAgent"),
                                                  AgentLabels.name(for: agent.rawValue)))
                        }
                        Text(verbatim: "⌘↵")
                            .font(metrics.monoFont(size: 10, weight: .regular))
                            .padding(.horizontal, metrics.size(5)).padding(.vertical, metrics.size(1))
                            .overlay(RoundedRectangle(cornerRadius: metrics.radius(.sm))
                                .strokeBorder(theme[.accentOn].opacity(0.5), lineWidth: metrics.size(1)))
                    }
                }
                .buttonStyle(AletheButtonStyle(.primary))
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(problem != nil || provisioning)
                .accessibilityIdentifier("editor.confirm")
            }
            .padding(.horizontal, metrics.size(22))
            .padding(.top, metrics.size(14)).padding(.bottom, metrics.size(18))
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(theme[.fg])
        .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius)
            .strokeBorder(theme[.borderStrong], lineWidth: metrics.size(1)))
        .newTerminalDropdownLayer()
        .onAppear(perform: loadInitial)
        .task { if router9.preferences.enabled { await router9.watch() } }
        .onChange(of: agent) { _, _ in unrestricted = startsUnrestricted; model = "" }
        .onChange(of: mode) { _, _ in keepAllowedAgent() }
        .onChange(of: orchestrate) { _, _ in keepAllowedAgent() }
    }

    @ViewBuilder private func agentIcon(_ kind: AgentKind) -> some View {
        if registry.descriptor(for: kind)?.isShell == true {
            WebIcon("terminal").webProfileSized(17)
        } else {
            AgentLogo(agent: kind.rawValue, size: 17)
                .frame(width: metrics.size(17), height: metrics.size(17))
                .clipped()
        }
    }

    func webField<Content: View>(_ key: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(7)) {
            Text(key).font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
            content()
        }
    }
}
