import AletheDesign
import AletheModel
import SwiftUI

struct CrashResumeSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var resume: CrashResumeController { environment.diagnostics.resume }

    var body: some View {
        if !resume.rows.isEmpty {
            VStack(alignment: .leading, spacing: metrics.space(.s)) {
                Text("crash.resumeAgentsTitle").font(metrics.font(.headline))
                Text("crash.resumeAgentsIntro")
                    .foregroundStyle(theme[.textSecondary])
                    .fixedSize(horizontal: false, vertical: true)
                Text("crash.resumeAgentsMessage")
                    .italic()
                    .foregroundStyle(theme[.textSecondary])
                    .padding(.leading, metrics.space(.s))
                    .overlay(alignment: .leading) { theme[.border].frame(width: metrics.size(2)) }
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(resume.rows) { row in
                    rowView(row)
                }
                footer
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("crash.resumeAgents")
        }
    }

    private func rowView(_ row: CrashResumeController.Row) -> some View {
        HStack(spacing: metrics.space(.s)) {
            AgentLogo(agent: row.agent, size: 16)
            VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                Text(verbatim: row.name).lineLimit(1)
                Text(verbatim: "\(row.projectName) · \(row.cwd)")
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textSecondary])
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(Text(verbatim: row.cwd))
            }
            Spacer(minLength: 0)
            if resume.phase != .review {
                Text(Self.statusKey(row.status)).font(metrics.font(.caption)).foregroundStyle(theme[.textTertiary])
            }
        }
        .accessibilityIdentifier("crash.resumeAgents.row.\(row.id)")
    }

    @ViewBuilder private var footer: some View {
        if resume.phase == .review {
            Button(actionTitle) {
                Task { await resume.resumeAll() }
            }
            .buttonStyle(AletheButtonStyle(.primary))
            .accessibilityIdentifier("crash.resumeAgents.start")
        } else {
            Text(verbatim: progress)
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textSecondary])
                .accessibilityIdentifier("crash.resumeAgents.progress")
        }
    }

    private var actionTitle: String {
        let key: String.LocalizationValue = if resume.rows.count == 1 {
            "crash.resumeAgentsActionOne"
        } else {
            "crash.resumeAgentsActionOther"
        }
        return String(format: String(localized: key), resume.rows.count)
    }

    private var progress: String {
        let total = resume.rows.count
        guard resume.phase == .done else {
            let done = resume.rows.count { $0.status == .sent || $0.status == .failed }
            return String(format: String(localized: "crash.resumeAgentsRunning"), done, total)
        }
        guard resume.sent == total else {
            return String(format: String(localized: "crash.resumeAgentsPartialBody"), resume.sent, total)
        }
        let key: String.LocalizationValue = if total == 1 {
            "crash.resumeAgentsDoneBodyOne"
        } else {
            "crash.resumeAgentsDoneBodyOther"
        }
        return String(format: String(localized: key), resume.sent)
    }

    private static func statusKey(_ status: ResumeStatus) -> LocalizedStringKey {
        let keys: [ResumeStatus: LocalizedStringKey] = [
            .queued: "crash.resumeStatusQueued", .sending: "crash.resumeStatusSending",
            .sent: "crash.resumeStatusSent", .failed: "crash.resumeStatusFailed",
        ]
        return keys[status] ?? "crash.resumeStatusQueued"
    }
}
