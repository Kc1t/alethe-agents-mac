import AletheDesign
import AletheGitControl
import SwiftUI

struct GitSuggestBar: View {
    let model: GitControlModel
    @State private var codexOptions: [CommitSuggestModel] = []
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    private var engine: CommitSuggestEngine { model.suggestEngine }

    var body: some View {
        HStack(spacing: metrics.size(2)) {
            Spacer(minLength: 0)
            WebMenu { menu } label: {
                HStack(spacing: metrics.size(3)) {
                    Text(verbatim: engineLabel).lineLimit(1)
                    Image(systemName: "chevron.down").font(metrics.font(size: 8))
                }
                .font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
                .padding(.horizontal, metrics.size(5)).frame(height: metrics.size(22)).contentShape(Rectangle())
            }
            .fixedSize()
            .help(Text(verbatim: format("git.suggest.engine", engineLabel)))
            .accessibilityIdentifier("git.suggest.engine")
            if model.suggesting {
                ProgressView().controlSize(.mini).frame(width: metrics.size(22), height: metrics.size(22))
                    .accessibilityIdentifier("git.suggest.busy")
            } else {
                GitWebIconButton(symbol: "sparkles", size: 22, glyph: 13, help: "git.suggest.action",
                                 disabled: !model.hasChangesToDescribe || model.busy,
                                 helpText: format("git.suggest.with", engineLabel)) { model.suggestMessage() }
                    .accessibilityIdentifier("git.suggest")
            }
        }
        .task(id: engine.agent) { await loadCodexModels() }
    }

    private var engineLabel: String {
        let name = engine.agent == "codex" ? "Codex" : "Claude Code"
        guard !engine.model.isEmpty else { return name }
        let listed = codexOptions.first { $0.value == engine.model }?.label
        return name + " · " + (listed ?? CommitSuggestModel.label(engine.model))
    }

    private var modelOptions: [CommitSuggestModel] {
        let listed = engine.agent == "codex" ? codexOptions : CommitSuggestModel.claudeOptions()
        let custom = engine.model.isEmpty || listed.contains { $0.value == engine.model }
            ? [] : [CommitSuggestModel(value: engine.model, label: CommitSuggestModel.label(engine.model))]
        return [CommitSuggestModel(value: "", label: "")] + custom + listed
    }

    @ViewBuilder private var menu: some View {
        heading("git.suggest.settings")
        ForEach(CommitSuggestEngine.agents, id: \.self) { agent in
            Button { model.suggestEngine = engine.switching(to: agent) } label: {
                WebMenuCheckRow(title: Text(verbatim: agent == "codex" ? "Codex" : "Claude Code"),
                                symbol: agent == "codex" ? "chevron.left.forwardslash.chevron.right" : "sparkles",
                                selected: engine.agent == agent)
            }
        }
        Divider()
        heading("git.suggest.model")
        ForEach(modelOptions) { option in
            Button { model.suggestEngine.model = option.value } label: {
                WebMenuCheckRow(title: modelTitle(option), symbol: "cpu", selected: engine.model == option.value)
            }
        }
        Divider()
        heading("git.suggest.effort")
        ForEach(CommitSuggestEngine.efforts, id: \.self) { effort in
            Button { model.suggestEngine.effort = effort } label: {
                WebMenuCheckRow(title: effortTitle(effort), symbol: "gauge.medium", selected: engine.effort == effort)
            }
        }
        Divider()
        Text("git.suggest.costNote").font(metrics.font(size: 10)).foregroundStyle(theme[.fgFaint])
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: metrics.size(220), alignment: .leading)
            .padding(.horizontal, metrics.size(8)).padding(.vertical, metrics.size(4))
    }

    private func heading(_ key: LocalizedStringKey) -> some View {
        Text(key).font(metrics.font(size: 10, weight: .semibold)).foregroundStyle(theme[.fgMuted])
            .padding(.horizontal, metrics.size(8)).padding(.top, metrics.size(4))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func modelTitle(_ option: CommitSuggestModel) -> Text {
        option.value.isEmpty ? Text("git.suggest.cliDefault") : Text(verbatim: option.label)
    }

    private func effortTitle(_ effort: String) -> Text {
        if effort == "low" { return Text("git.suggest.effort.low") }
        if effort == "medium" { return Text("git.suggest.effort.medium") }
        if effort == "high" { return Text("git.suggest.effort.high") }
        return Text("git.suggest.cliDefault")
    }

    private func loadCodexModels() async {
        guard engine.agent == "codex", codexOptions.isEmpty, let list = GitControlModel.codexModels else { return }
        codexOptions = await list()
    }
}
