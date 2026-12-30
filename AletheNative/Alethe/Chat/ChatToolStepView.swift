import AletheChat
import AletheDesign
import SwiftUI

struct ChatToolStepView: View {
    private static let resultLimit = 12_000

    let tool: ChatToolBlock
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatFolder) private var folder
    @Environment(\.openURL) private var openURL
    @State private var linking = false

    private var running: Bool { tool.endedAt == nil || tool.task?.status == .running }

    var body: some View {
        let look = ChatToolLook(tool: tool, folder: folder)
        ChatStepRow(icon: look.icon, title: Text(verbatim: look.label), argument: look.argument,
                    summary: look.summary, failed: look.failed, errored: tool.isError == true, running: running,
                    since: tool.startedAt, progress: tool.task?.status == .running ? look.progress : nil,
                    opens: look.opens) { detail(look) }
        if let image = ChatMedia.toolImage(tool) {
            ChatImageView(source: URL(filePath: ChatMedia.localPath(image, cwd: folder)),
                          alt: ChatMedia.relativePath(image, cwd: folder))
                .padding(.top, metrics.size(4))
                .padding(.bottom, metrics.size(6))
                .padding(.leading, metrics.size(22))
        }
    }

    private func detail(_ look: ChatToolLook) -> some View {
        let diffs = tool.isError == true ? [] : look.diffs
        return VStack(alignment: .leading, spacing: metrics.size(8)) {
            if let command = look.command { mono("$ " + command, tone: .fg) }
            if !look.children.isEmpty { ChatStepsCard(blocks: look.children, nested: true) }
            ForEach(diffs, id: \.path) { ChatDiffView(diff: $0) }
            if let path = look.openPath, diffs.isEmpty { openLink(path) }
            if look.hasResult, diffs.isEmpty, let result = tool.result {
                ChatClippedScroll(limit: 280) { mono(String(result.prefix(Self.resultLimit)), tone: .fgMuted) }
            }
        }
    }

    private func mono(_ text: String, tone: ThemeToken) -> some View {
        Text(verbatim: text)
            .font(metrics.monoFont(size: 11.5))
            .lineSpacing(metrics.size(4))
            .foregroundStyle(theme[tone])
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func openLink(_ path: String) -> some View {
        Button { openURL(URL(filePath: ChatMedia.localPath(path, cwd: folder))) } label: {
            HStack(spacing: metrics.size(5)) {
                WebIcon("arrow.up.right.square").webProfileSized(11)
                Text("chat.tool.openFile").font(metrics.font(size: 11.5)).underline(linking)
            }
            .foregroundStyle(theme[.fgMuted])
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { linking = $0 }
    }
}

struct ChatClippedScroll<Content: View>: View {
    let limit: CGFloat
    @ViewBuilder let content: () -> Content
    @Environment(\.metrics) private var metrics
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            content().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .webScrollStyle()
        .scrollDisabled(height <= metrics.size(limit))
        .frame(height: min(max(height, metrics.size(16)), metrics.size(limit)))
    }
}

struct ChatDiffView: View {
    let diff: ChatFileDiff
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatFolder) private var folder
    @Environment(\.openURL) private var openURL

    var body: some View {
        let stats = ChatDiffSources.stats([diff])
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: metrics.size(8)) {
                Button { openURL(URL(filePath: ChatMedia.localPath(diff.path, cwd: folder))) } label: {
                    Text(verbatim: ChatMedia.relativePath(diff.path, cwd: folder))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(theme[.fg])
                }
                .buttonStyle(.plain)
                .help(Text("chat.tool.openFile"))
                Spacer(minLength: 0)
                Text(verbatim: "+\(stats.added)").foregroundStyle(theme[.statusWorking])
                Text(verbatim: "−\(stats.removed)").foregroundStyle(theme[.statusOffline])
            }
            .font(metrics.monoFont(size: 11.5))
            .padding(.horizontal, metrics.size(10))
            .padding(.vertical, metrics.size(5))
            if !diff.hunks.isEmpty {
                theme[.borderSubtle].frame(height: metrics.size(1))
                ChatClippedScroll(limit: 320) { lines }
            }
        }
        .modifier(ChatCard(radius: metrics.radius(.md), fill: .bgSunken))
    }

    private var lines: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(ChatDiffLine.lines(of: diff)) { line in
                if line.opensHunk { ChatDashedRule() }
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(verbatim: line.number)
                        .foregroundStyle(theme[.fgFaint])
                        .frame(width: metrics.size(34), alignment: .trailing)
                        .padding(.trailing, metrics.size(8))
                    Text(verbatim: line.sign)
                        .foregroundStyle(theme[line.added ? .statusWorking : .statusOffline])
                        .frame(width: metrics.size(14), alignment: .leading)
                    Text(verbatim: line.text)
                        .foregroundStyle(theme[line.sign.isEmpty ? .fgMuted : .fg])
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(metrics.monoFont(size: 11.5))
                .padding(.vertical, metrics.size(1.5))
                .background(background(line))
            }
        }
        .textSelection(.enabled)
    }

    private func background(_ line: ChatDiffLine) -> Color {
        if line.sign.isEmpty { return .clear }
        return theme[line.added ? .statusWorkingSoft : .statusOfflineSoft]
    }
}

private struct ChatDashedRule: View {
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        GeometryReader { area in
            Path { path in
                path.move(to: CGPoint(x: 0, y: area.size.height / 2))
                path.addLine(to: CGPoint(x: area.size.width, y: area.size.height / 2))
            }
            .stroke(theme[.border], style: StrokeStyle(lineWidth: metrics.size(1),
                                                       dash: [metrics.size(3), metrics.size(3)]))
        }
        .frame(height: metrics.size(1))
    }
}

struct ChatDiffLine: Identifiable {
    let id: Int
    let number: String
    let sign: String
    let text: String
    var opensHunk = false

    var added: Bool { sign == "+" }

    static func lines(of diff: ChatFileDiff) -> [ChatDiffLine] {
        var lines: [ChatDiffLine] = []
        for (index, hunk) in diff.hunks.enumerated() {
            var old = hunk.oldStart
            var new = hunk.newStart
            for (position, line) in hunk.lines.enumerated() {
                let sign = line.hasPrefix("+") ? "+" : line.hasPrefix("-") ? "-" : ""
                lines.append(ChatDiffLine(id: lines.count, number: String(sign == "-" ? old : new), sign: sign,
                                          text: String(line.dropFirst()),
                                          opensHunk: index > 0 && position == 0))
                if sign != "+" { old += 1 }
                if sign != "-" { new += 1 }
            }
        }
        return lines
    }
}
