import AletheAgents
import AletheDesign
import AletheModel
import AppKit
import SwiftUI

struct QuickLaunch: View {
    let workspace: WorkspaceModel
    var compactToolbar = false
    var placeholder: LocalizedStringKey = "home.quick.placeholder"
    var onTyping: () -> Void = {}
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.undoManager) private var undoManager
    @State private var prompt = ""
    @State private var agent: AgentKind = .claude
    @State private var workingDirectory: String?
    @State private var unrestricted = false
    @FocusState private var focused: Bool

    private var agents: [AgentKind] {
        let enabled = AgentRegistry.builtin.enabledKinds(environment.preferences?.document.enabledAgents)
        if metrics.isWebInterface {
            return [AgentKind.claude, .codex, .copilot, .cursor, .antigravity, .opencode]
                .filter { enabled.contains($0) }
        }
        return enabled.filter { $0 != .shell }
    }
    private var project: Project? {
        workspace.document.recentProjectIDs(limit: 1).first.flatMap(workspace.document.project)
    }
    private var descriptor: AgentDescriptor? { AgentRegistry.builtin.descriptor(for: agent) }

    private func webAgentName(_ kind: AgentKind) -> String {
        kind == .claude ? "Claude" : AgentLabels.name(for: kind.rawValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(4)) {
            if !metrics.isWebInterface {
            HStack(spacing: metrics.size(6)) {
                AletheStatusDot(.statusOffline, side: 7)
                AletheStatusDot(.statusWaiting, side: 7)
                AletheStatusDot(.statusWorking, side: 7)
                (metrics.isWebInterface ? Text(verbatim: "alethe@workspace:~") : Text("home.quick.title"))
                    .font(metrics.monoFont(size: 9))
                    .foregroundStyle(theme[metrics.isWebInterface ? .fg : .textTertiary])
                    .padding(.leading, metrics.size(metrics.isWebInterface ? 4 : 0))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, metrics.size(11))
            .frame(height: metrics.size(27))
            .background(theme[.bgSunken].opacity(metrics.isWebInterface ? 0.78 : 1))
            .modifier(HomeWebTerminalBarClip())
            .padding(.horizontal, -metrics.size(7))
            .padding(.top, -metrics.size(7))
            .overlay(alignment: .bottom) { theme[.border].frame(height: metrics.size(1)) }
            }
            HStack(spacing: metrics.size(8)) {
                if !metrics.isWebInterface {
                    Text(verbatim: "›").font(metrics.monoFont(size: 17)).foregroundStyle(theme[.accent])
                }
                Group {
                    if metrics.isWebInterface {
                        TextField(text: $prompt) {
                            Text(placeholder).foregroundStyle(theme[.fgFaint])
                        }
                        .lineLimit(1)
                        .foregroundStyle(theme[.fg])
                    } else {
                        TextField("home.quick.placeholder", text: $prompt, axis: .vertical)
                            .lineLimit(1...(focused ? 6 : 1))
                    }
                }
                .textFieldStyle(.plain)
                .font(metrics.isWebInterface ? metrics.font(size: 15) : metrics.monoFont(size: 12))
                .focused($focused)
                .onSubmit(send)
                .accessibilityIdentifier("home.quick.prompt")
            }
            .padding(.horizontal, metrics.size(9))
            .padding(.trailing, metrics.isWebInterface ? metrics.size(110) : 0)
            .frame(minHeight: metrics.size(42))
            .overlay(alignment: .bottom) {
                if !metrics.isWebInterface { theme[.border].frame(height: metrics.size(1)) }
            }
            if metrics.isWebInterface {
                toolbar(horizontal: !compactToolbar)
            } else {
                toolbar(horizontal: true)
            }
        }
        .padding(metrics.size(7))
        .frame(maxWidth: metrics.size(620))
        .background(theme[.fg].opacity(metrics.isWebInterface ? 0.04 : 0), in: RoundedRectangle(cornerRadius: corner))
        .background(theme[.bg], in: RoundedRectangle(cornerRadius: corner))
        .overlay(RoundedRectangle(cornerRadius: corner)
            .strokeBorder(theme[metrics.isWebInterface ? .borderStrong : .border], lineWidth: metrics.size(1)))
        .shadow(color: metrics.isWebInterface
                ? (metrics.style == .clean ? .clear : theme[.bg].opacity(0.48)) : theme.shadow(.lg).color.color,
                radius: metrics.size(metrics.isWebInterface ? 36 : theme.shadow(.lg).blur),
                x: metrics.isWebInterface ? 0 : metrics.size(theme.shadow(.lg).x),
                y: metrics.size(metrics.isWebInterface ? 14 : theme.shadow(.lg).y))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.lg)).strokeBorder(focused && !metrics.isWebInterface ?
            theme[.accentBorder] : .clear))
        .onChange(of: prompt) { onTyping() }
        .onAppear {
            if metrics.isWebInterface {
                agent = agents.contains(.claude) ? .claude : agents.first ?? .claude
                unrestricted = false
            } else {
                let last = AgentRegistry.builtin.parse(environment.preferences?.document.lastAgent)
                agent = last.flatMap { agents.contains($0) ? $0 : nil } ?? agents.first ?? .claude
                unrestricted = environment.preferences?.document.alwaysStartUnrestricted == true
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.quick")
    }

    private var corner: CGFloat { metrics.isWebInterface ? metrics.size(12) : metrics.radius(.lg) }

    @ViewBuilder private func toolbar(horizontal: Bool) -> some View {
        if horizontal {
            HStack(spacing: metrics.size(5)) {
                agentControl
                projectControl
                modeControl
                if metrics.isWebInterface { Spacer(minLength: 0) }
                sendControl
            }
            .labelsHidden()
            .controlSize(.small)
        } else {
            VStack(spacing: metrics.size(5)) {
                HStack(spacing: metrics.size(5)) {
                    agentControl
                    projectControl
                }
                HStack(spacing: metrics.size(5)) {
                    modeControl
                        .frame(maxWidth: .infinity, alignment: .leading)
                    sendControl
                }
            }
            .labelsHidden()
            .controlSize(.small)
        }
    }

    @ViewBuilder private var agentControl: some View {
        Group {
            if metrics.isWebInterface {
                WebDropdown(selection: $agent, options: agents, menuStyle: .homeAgent, trigger: { value, state in
                    AnyView(HStack(spacing: metrics.size(6)) {
                        AgentLogo(agent: value.rawValue, size: 15,
                                  templateColor: theme[AgentTokens.accent(for: value.rawValue)])
                            .frame(width: metrics.size(15), height: metrics.size(15)).clipped()
                        Text(verbatim: webAgentName(value)).lineLimit(1)
                        WebIcon("chevron.down").webProfileSized(10).font(metrics.font(size: 10))
                    }.modifier(HomeChoiceTrigger(open: state.open)))
                }) { kind in
                    HStack(spacing: metrics.size(9)) {
                        AgentLogo(agent: kind.rawValue, size: 19)
                            .frame(width: metrics.size(19), height: metrics.size(19))
                        Text(verbatim: webAgentName(kind)).frame(maxWidth: .infinity, alignment: .leading)
                        if agent == kind {
                            Image(systemName: "checkmark").font(metrics.font(size: 12)).foregroundStyle(theme[.accent])
                        }
                    }
                }
            } else {
                AletheSelect(selection: $agent, options: agents) {
                    Text(verbatim: AgentLabels.name(for: $0.rawValue))
                }
            }
        }
        .frame(width: metrics.isWebInterface ? nil : metrics.size(145))
        .fixedSize(horizontal: metrics.isWebInterface, vertical: false)
        .modifier(HomeWebHelp(text: String(localized: "home.quick.agent")))
        .accessibilityLabel(Text("home.quick.agent"))
        .accessibilityIdentifier("home.quick.agent")
    }

    @ViewBuilder private var projectControl: some View {
        Button(action: chooseFolder) {
            if metrics.isWebInterface {
                HStack(spacing: metrics.size(6)) {
                    WebIcon("folder").webProfileSized(13)
                    if let folder = workingDirectory ?? project?.folder {
                        Text(verbatim: URL(fileURLWithPath: folder).lastPathComponent)
                            .lineLimit(1).truncationMode(.tail)
                    } else { Text("home.quick.project") }
                    WebIcon("chevron.down").webProfileSized(10)
                }
                .modifier(HomeChoiceTrigger(open: false))
            } else {
                Label {
                    if let folder = workingDirectory ?? project?.folder {
                        Text(verbatim: (folder as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1).truncationMode(.middle)
                    } else { Text("home.quick.project") }
                } icon: { WebIcon("folder").webProfileSized(14) }
            }
        }
        .modifier(QuickProjectStyle())
        .modifier(HomeWebHelp(text: workingDirectory ?? project?.folder ?? String(localized: "home.quick.project")))
        .accessibilityLabel(Text("home.quick.project"))
        .accessibilityIdentifier("home.quick.project")
    }

    @ViewBuilder private var modeControl: some View {
        if metrics.isWebInterface || descriptor?.unrestrictedFlag != nil {
            Group {
                if metrics.isWebInterface {
                    WebDropdown(selection: $unrestricted, options: [false, true], menuStyle: .homeMode, trigger: { value, state in
                        AnyView(HStack(spacing: metrics.size(5)) {
                            Image(systemName: "lock").font(metrics.font(size: 11))
                            Text(value ? "home.web.unrestricted" : "home.quick.normal").lineLimit(1)
                            WebIcon("chevron.down").webProfileSized(10).font(metrics.font(size: 10))
                        }.modifier(HomeChoiceTrigger(open: state.open)))
                    }) { value in
                        HStack(spacing: metrics.size(8)) {
                            Image(systemName: "lock").font(metrics.font(size: 11))
                            Text(value ? "home.web.unrestricted" : "home.quick.normal")
                        }
                    }
                } else {
                    Picker("home.quick.mode", selection: $unrestricted) {
                        Text("home.quick.normal").tag(false)
                        Text("home.quick.unrestricted").tag(true)
                    }
                }
            }
            .fixedSize()
            .accessibilityLabel(Text("home.quick.mode"))
            .accessibilityIdentifier("home.quick.mode")
        }
    }
}

extension QuickLaunch {
    @ViewBuilder private var sendControl: some View {
        if metrics.isWebInterface {
            Button(action: send) {
                WebIcon("arrow.up").webProfileSized(14)
            }
            .buttonStyle(HomeQuickSendStyle())
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(project == nil || agents.isEmpty)
            .help(Text("home.quick.send"))
            .accessibilityLabel(Text("home.quick.send"))
            .accessibilityIdentifier("home.quick.send")
        } else {
        Button(action: send) { Label { Text("home.quick.send") } icon: { WebIcon("paperplane").webProfileSized(14) }
            .labelStyle(.iconOnly)
            .frame(width: metrics.size(38), height: metrics.size(30))
            .background(theme[.accent], in: RoundedRectangle(cornerRadius: metrics.radius(metrics.isWebInterface ? .md : .sm)))
            .foregroundStyle(theme[.accentOn])
        }
            .buttonStyle(.plain)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(project == nil || agents.isEmpty || (!metrics.isWebInterface &&
                prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            .opacity(project == nil || agents.isEmpty || (!metrics.isWebInterface &&
                prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? (metrics.isWebInterface ? 0.45 : 0.5) : 1)
            .accessibilityLabel(Text("home.quick.send"))
            .accessibilityIdentifier("home.quick.send")
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = (workingDirectory ?? project?.folder).map { URL(fileURLWithPath: $0) }
        panel.begin { response in
            if response == .OK, let url = panel.url { workingDirectory = url.path }
        }
    }

    private func send() {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let project, !text.isEmpty, agents.contains(agent) else { return }
        let tab = PaneTab(agent: agent.rawValue, workingDirectory: workingDirectory ?? project.folder,
                          unrestricted: descriptor?.unrestrictedFlag != nil && unrestricted, initialPrompt: text)
        workspace.update(undoManager: undoManager, actionName: String(localized: "undo.newTerminal")) {
            $0.openInTab(project.id)
            $0.addPane(to: project.id, tab: tab)
        }
        environment.preferences?.update { $0.lastAgent = agent.rawValue }
        prompt = ""
        environment.showingHome = false
    }
}
