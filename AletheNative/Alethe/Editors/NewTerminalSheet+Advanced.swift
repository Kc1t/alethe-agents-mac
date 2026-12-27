import AletheAgents
import AletheDesign
import AletheGit
import AletheIntegrations
import AletheModel
import AppKit
import SwiftUI

extension NewTerminalSheet {
    var webAdvanced: some View {
        VStack(alignment: .leading, spacing: metrics.size(10)) {
            if targetPane == nil {
                WebDropdown(selection: $projectID, options: workspace.document.projects.map { Optional($0.id) }) { id in
                    Text(verbatim: workspace.document.projects.first { Optional($0.id) == id }?.name ?? "")
                }.accessibilityLabel(Text("newTerminal.project"))
                .onChange(of: projectID) { _, _ in
                    folder = project?.folder ?? ""
                    gridChoice = NewTerminalGridChoice(project?.shownGridID)
                    loadWorktreeDefaults()
                }
                if let project {
                    NewTerminalGridRow(
                        project: project,
                        choice: $gridChoice
                    ) {
                        if problem == nil { create() }
                    }
                }
            }
            if !chatting && ModelDiscovery.modelFlag(for: agent) != nil {
                LabeledContent("newTerminal.model") {
                    HStack {
                        WebModelDropdown(selection: $model, models: models,
                            provider: AgentLabels.name(for: agent.rawValue), loading: modelsLoading,
                            includesDefault: true)
                            .accessibilityLabel(Text("newTerminal.model.choices"))
                            .accessibilityIdentifier("newTerminal.model.choices")
                    }.accessibilityElement(children: .contain)
                        .accessibilityIdentifier("newTerminal.model")
                }
                .task(id: agent) { await discoverModels() }
            }

            if descriptor?.unrestrictedFlag != nil {
                webPermission("newTerminal.unrestricted", detail: String(localized: "newTerminal.web.permissionDetail"),
                              symbol: "bolt", value: $unrestricted)
                .accessibilityIdentifier("newTerminal.unrestricted")
            }

            if routingAvailable && !chatting { router9Rows }

            if descriptor?.isShell == false && !chatting {
                Toggle(isOn: $ownWorktree) {
                    Text("newTerminal.worktree")
                    Text("newTerminal.worktree.detail").font(metrics.font(.footnote))
                }
                .accessibilityIdentifier("newTerminal.worktree")
                if ownWorktree {
                    WebDropdown(selection: $worktreeMode, options: [.gitWorktree, .localCopy]) {
                        Text($0 == .gitWorktree ? "newTerminal.worktree.mode.gitWorktree"
                            : "newTerminal.worktree.mode.localCopy")
                    }.accessibilityLabel(Text("newTerminal.worktree.mode"))
                        .accessibilityIdentifier("newTerminal.worktreeMode")
                }
                if let worktreeError {
                    VStack(alignment: .leading, spacing: metrics.space(.xs)) {
                        Text("newTerminal.worktree.failed")
                        Text(verbatim: worktreeError).font(metrics.font(.footnote).monospaced())
                    }
                    .foregroundStyle(theme[.statusStopped])
                    .accessibilityIdentifier("newTerminal.worktreeError")
                }
            }

            if descriptor?.isShell == false && !orchestrating && !chatting {
                LabeledContent("newTerminal.prompt") {
                    TextEditor(text: $prompt)
                        .font(metrics.font(.body))
                        .frame(minHeight: metrics.size(70))
                        .scrollContentBackground(.hidden)
                        .padding(metrics.space(.xs))
                        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
                        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.sm)).strokeBorder(theme[.border]))
                        .accessibilityIdentifier("newTerminal.prompt")
                }
            }

            webField("newTerminal.web.folderPath") {
                TextField(text: $folder) { Text("newTerminal.folder") }
                    .textFieldStyle(.plain)
                    .font(metrics.monoFont(size: 11, weight: .regular))
                    .focused($pathFocused)
                    .padding(.horizontal, metrics.size(10))
                    .frame(height: metrics.size(32))
                    .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.size(8)))
                    .overlay(RoundedRectangle(cornerRadius: metrics.size(8))
                        .strokeBorder(theme[pathFocused ? .accent : .border], lineWidth: metrics.size(1)))
                    .accessibilityIdentifier("newTerminal.folder.path")
            }
        }
        .font(metrics.font(size: 12))
    }

    var folderChoices: [String] {
        var seen = Set<String>()
        return ([folder] + workspace.document.projects.map(\.folder)).filter {
            !$0.isEmpty && seen.insert($0).inserted
        }
    }

    private func webPermission(_ title: LocalizedStringKey, detail: String, symbol: String,
                               value: Binding<Bool>) -> some View {
        Button { value.wrappedValue.toggle() } label: {
            HStack(spacing: metrics.size(11)) {
                WebIcon(symbol).webProfileSized(16)
                    .frame(width: metrics.size(26), height: metrics.size(26))
                    .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.size(8)))
                VStack(alignment: .leading, spacing: metrics.size(3)) {
                    Text(title).font(metrics.font(size: 12, weight: .semibold))
                    Text(verbatim: detail).font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text(value.wrappedValue ? "newTerminal.web.on" : "newTerminal.web.off")
                    .textCase(.uppercase)
                    .font(metrics.font(size: 9, weight: .bold))
                    .padding(.horizontal, metrics.size(7)).padding(.vertical, metrics.size(3))
                    .background(theme[.panel], in: Capsule())
            }
            .padding(.horizontal, metrics.size(12)).padding(.vertical, metrics.size(9))
            .frame(minHeight: metrics.size(52))
            .background(theme[value.wrappedValue ? .statusWaitingSoft : .bgElevated],
                        in: RoundedRectangle(cornerRadius: metrics.size(12)))
            .overlay(RoundedRectangle(cornerRadius: metrics.size(12))
                .strokeBorder(theme[value.wrappedValue ? .statusWaiting : .border], lineWidth: metrics.size(1)))
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(value.wrappedValue ? "newTerminal.web.on" : "newTerminal.web.off"))
    }

    @ViewBuilder var router9Rows: some View {
        Toggle(isOn: $useRouter9) {
            Text("newTerminal.router9")
            Text("newTerminal.router9.detail").font(metrics.font(.footnote))
        }
        .accessibilityIdentifier("newTerminal.router9")
        if useRouter9, !router9.isRunning {
            Button(router9.busy ? LocalizedStringKey("newTerminal.router9.starting") : "newTerminal.router9.stopped") {
                Task { await router9.startRouter() }
            }
            .disabled(router9.busy)
            .accessibilityIdentifier("newTerminal.router9.start")
        }
        Toggle(isOn: Binding(get: { router9.preferences.defaultForNewAgents },
                             set: { value in router9.update { $0.defaultForNewAgents = value } })) {
            Text("router9.defaultForNewAgents")
        }
        .accessibilityIdentifier("newTerminal.router9.always")
    }
}
