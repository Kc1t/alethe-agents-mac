import AletheDesign
import AletheModel
import AletheOrchestrator
import SwiftUI

struct CodexModelChoices: Equatable {
    var models: [CodexModelOption]?
    var failed = false

    static let claudeEfforts = ["low", "medium", "high", "xhigh", "max"]

    func efforts(for role: OrchestrationRole, model: String?) -> [String] {
        role.agent == "codex" ? CodexModelList.efforts(for: model, in: models ?? []) : Self.claudeEfforts
    }

    func listed(for role: OrchestrationRole) -> [CodexModelOption] {
        role.agent == "codex" ? models ?? [] : []
    }
}

extension OrchestratorService {
    func codexModelChoices() async -> CodexModelChoices {
        do {
            return CodexModelChoices(models: try await codexModels())
        } catch {
            return CodexModelChoices(failed: true)
        }
    }
}

struct OrchestrationRoleModelFields: View {
    let role: OrchestrationRole
    let codex: CodexModelChoices
    let save: (OrchestrationRole) -> Void
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        if metrics.isWebInterface {
            VStack(alignment: .leading, spacing: metrics.size(2)) {
                modelDropdown
                if role.agent == "codex", codex.failed {
                    label("settings.orchestration.orchestrationModelsFailed").font(metrics.font(size: 10))
                        .foregroundStyle(theme[.fgMuted]).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(width: metrics.size(120))
        } else {
            TextField(text: text(\.model), prompt: label("orchestrationCliDefault")) { label("orchestrationModel") }
                .modifier(ProjectGroupWebInput()).frame(width: metrics.size(120))
        }
        InterfaceSelect(selection: text(\.effort),
                        options: [""] + codex.efforts(for: role, model: role.model)) { value in
            if value.isEmpty { label("orchestrationModelDefault") } else { Text(verbatim: value) }
        }.frame(width: metrics.size(96))
    }

    private var listed: [CodexModelOption] { codex.listed(for: role) }

    private var modelOptions: [String] {
        let values = listed.map(\.model)
        let kept = role.model.map { values.contains($0) ? [] : [$0] } ?? []
        return [""] + values + kept
    }

    private func name(_ value: String) -> String {
        listed.first { $0.model == value }?.name ?? value
    }

    private var modelDropdown: some View {
        WebDropdown(selection: Binding { role.model ?? "" } set: { setModel($0) }, options: modelOptions,
            searchable: true, searchText: { name($0) }, customValue: { $0 },
            customOptionLabel: { String(localized: "dropdown.orchestration.custom")
                .replacingOccurrences(of: "{value}", with: $0) },
            label: { value in
                if value.isEmpty { label("orchestrationCliDefault") } else { Text(verbatim: name(value)) }
            }).accessibilityLabel(label("orchestrationModel"))
    }

    private func setModel(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        var next = role
        next.model = trimmed.isEmpty ? nil : trimmed
        if let effort = role.effort, !codex.efforts(for: role, model: next.model).contains(effort) { next.effort = nil }
        save(next)
    }

    private func text(_ path: WritableKeyPath<OrchestrationRole, String?>) -> Binding<String> {
        Binding { role[keyPath: path] ?? "" } set: { value in
            var next = role
            next[keyPath: path] = value.isEmpty ? nil : value
            save(next)
        }
    }
}
