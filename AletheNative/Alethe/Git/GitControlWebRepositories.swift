import AletheDesign
import AletheGit
import AletheGitControl
import AletheModel
import SwiftUI

extension GitControlSheet {
    @ViewBuilder
    func webRepositoryTitle(_ model: GitControlModel) -> some View {
        if model.repositories.count > 1 {
            GitRepositoryPicker(model: model) { repository in
                model.selectRepository(repository)
                history = tab == .history ? makeHistory(model) : nil
            }
        } else {
            Text(verbatim: project?.name ?? model.folder.lastPathComponent)
                .font(metrics.font(size: 11, weight: 650))
        }
    }

    func webSuggestBar(_ model: GitControlModel) -> some View {
        GitSuggestBar(model: model)
    }

    func diffContent(_ entry: GitStatusEntry, staged: Bool) -> PaneContent {
        guard metrics.isWebInterface, let root = model?.root else {
            return .diff(path: model?.folderRelativePath(entry.path) ?? entry.path, staged: staged)
        }
        return .diff(path: entry.path, staged: staged, repoRoot: root.path)
    }
}

struct GitCountBadge: View {
    let count: Int
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        Text(verbatim: "\(count)").font(metrics.font(size: 9).monospacedDigit())
            .foregroundStyle(theme[.fgMuted])
            .padding(.horizontal, metrics.size(5))
            .frame(minWidth: metrics.size(16), minHeight: metrics.size(16))
            .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.size(8)))
    }
}

struct GitRepositoryPicker: View {
    let model: GitControlModel
    let pick: (DiscoveredRepository) -> Void
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        WebMenu {
            ForEach(model.repositories) { repository in
                Button { pick(repository) } label: { row(repository) }
                    .disabled(model.busy || model.suggesting)
                    .accessibilityIdentifier("git.repository.\(repository.relative)")
            }
        } label: {
            HStack(spacing: metrics.size(5)) {
                Image(systemName: "folder").font(metrics.font(size: 12))
                Text(verbatim: model.selectedRepository?.name ?? model.folder.lastPathComponent)
                    .font(metrics.font(size: 11, weight: 650)).lineLimit(1)
                if model.otherRepositoriesWithChanges > 0 { GitCountBadge(count: model.otherRepositoriesWithChanges) }
                Image(systemName: "chevron.down").font(metrics.font(size: 9)).foregroundStyle(theme[.fgMuted])
            }
            .foregroundStyle(theme[.fg]).contentShape(Rectangle())
        }
        .fixedSize()
        .help(Text(verbatim: helpText))
        .accessibilityLabel(Text("git.bar.repository"))
        .accessibilityIdentifier("git.repository")
    }

    private var helpText: String {
        String(localized: "git.bar.repository") + ": " + (model.selectedRepository?.name ?? "")
    }

    private func row(_ repository: DiscoveredRepository) -> some View {
        HStack(spacing: metrics.size(10)) {
            Image(systemName: "folder").webProfileSized(14)
            VStack(alignment: .leading, spacing: metrics.size(1)) {
                Text(verbatim: repository.name)
                if !repository.relative.isEmpty {
                    Text(verbatim: repository.relative).font(metrics.font(size: 9)).foregroundStyle(theme[.fgFaint])
                }
            }
            Spacer(minLength: metrics.size(8))
            if let count = model.changeCounts[repository.root.path], count > 0 { GitCountBadge(count: count) }
            Image(systemName: "checkmark").webProfileSized(11)
                .opacity(repository.root.path == model.root?.path ? 1 : 0)
        }
    }
}
