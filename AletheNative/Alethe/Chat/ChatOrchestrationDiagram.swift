import AletheChat
import AletheDesign
import AletheOrchestrator
import SwiftUI

struct ChatOrchestrationDiagram: View {
    private static let promptLength = 120
    private static let specLength = 60
    private static let nodeWidth: CGFloat = 150
    private static var doneTitle: LocalizedStringKey { "chat.orchestration.diagram.done" }
    private static var resultTitle: LocalizedStringKey { "chat.orchestration.diagram.result" }
    private static var doneDetail: LocalizedStringKey { "chat.orchestration.diagram.reportDone" }
    private static var resultDetail: LocalizedStringKey { "chat.orchestration.diagram.loop" }

    let prompt: String
    let workers: [ChatWorkerItem]
    let settled: Bool
    let onOpen: (String) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(spacing: metrics.space(.xs)) {
            node(icon: "person", tone: .textSecondary) {
                Text(verbatim: promptText).foregroundStyle(theme[.textPrimary])
            }
            arrow
            node(icon: "point.3.connected.trianglepath.dotted", tone: .accent) {
                VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                    Text("chat.orchestration.diagram.lead").foregroundStyle(theme[.textPrimary])
                    Text("chat.orchestration.diagram.leadDetail").foregroundStyle(theme[.textTertiary])
                }
            }
            arrow
            Text(verbatim: String(format: String(localized: "chat.orchestration.diagram.plan"), workers.count))
                .foregroundStyle(theme[.textTertiary])
            LazyVGrid(columns: [GridItem(.adaptive(minimum: metrics.size(Self.nodeWidth)), spacing: metrics.space(.s))],
                      spacing: metrics.space(.s)) {
                ForEach(workers) { worker in
                    Button { onOpen(worker.id) } label: { workerNode(worker) }
                        .buttonStyle(.plain)
                }
            }
            arrow
            node(icon: settled ? "checkmark.seal" : "tray", tone: settled ? .statusActive : .textTertiary) {
                VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                    Text(settled ? Self.doneTitle : Self.resultTitle).foregroundStyle(theme[.textPrimary])
                    Text(settled ? Self.doneDetail : Self.resultDetail).foregroundStyle(theme[.textTertiary])
                }
            }
        }
        .font(metrics.font(.caption))
        .padding(metrics.space(.m))
        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.orchestration.diagram")
    }

    private var promptText: String {
        let line = ChatOrchestration.firstLine(prompt, max: Self.promptLength)
        return line.isEmpty ? String(localized: "chat.orchestration.diagram.promptFallback") : line
    }

    private var arrow: some View {
        WebIcon("arrow.down").webProfileSized(13).font(metrics.font(size: 10)).foregroundStyle(theme[.textQuaternary])
    }

    private func node(icon: String, tone: ThemeToken, @ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: .top, spacing: metrics.space(.s)) {
            WebIcon(icon).webProfileSized(13).foregroundStyle(theme[tone])
            content()
            Spacer(minLength: 0)
        }
        .padding(metrics.space(.s))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.sm)).stroke(theme[.borderSubtle]))
    }

    private func workerNode(_ worker: ChatWorkerItem) -> some View {
        VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
            HStack(spacing: metrics.space(.xs)) {
                ChatWorkerPhaseMark(phase: worker.phase)
                AgentLogo(agent: worker.agent, size: 13)
                Text(verbatim: worker.phaseText).foregroundStyle(theme[ChatWorkerPhaseMark.color(worker.phase)])
            }
            Text(verbatim: ChatOrchestration.firstLine(worker.spec, max: Self.specLength))
                .foregroundStyle(theme[.textPrimary])
                .lineLimit(2)
            Text(verbatim: worker.modelText).foregroundStyle(theme[.textTertiary]).lineLimit(1)
        }
        .padding(metrics.space(.s))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.sm))
            .stroke(theme[worker.phase == .blocked ? .statusWaiting : .borderSubtle]))
        .contentShape(Rectangle())
    }
}
