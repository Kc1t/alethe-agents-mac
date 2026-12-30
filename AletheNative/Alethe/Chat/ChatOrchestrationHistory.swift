import AletheChat
import AletheDesign
import AletheOrchestrator
import SwiftUI

enum ChatFailureText {
    static var keys: [ChatFailureReason: String.LocalizationValue] {
        [
            .limit: "chat.orchestration.reason.limit", .error: "chat.orchestration.reason.error",
            .stopped: "chat.orchestration.reason.stopped",
        ]
    }

    static func text(_ reason: ChatFailureReason) -> String {
        keys[reason].map { String(localized: $0) } ?? reason.rawValue
    }
}

struct ChatEarlierAttemptsView: View {
    private static let specLength = 70

    let attempts: [ChatEarlierAttempt]
    let nextRun: String?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        if !attempts.isEmpty {
            VStack(alignment: .leading, spacing: metrics.space(.xs)) {
                Text("chat.orchestration.earlier").foregroundStyle(theme[.textTertiary])
                ForEach(attempts, id: \.job.id) { attempt in
                    HStack(spacing: metrics.space(.s)) {
                        AgentLogo(agent: attempt.job.agent, size: 13)
                        Text(verbatim: ChatOrchestration.firstLine(attempt.job.spec, max: Self.specLength))
                            .foregroundStyle(theme[.textSecondary])
                            .lineLimit(1)
                        Text(verbatim: ChatFailureText.text(attempt.reason))
                            .foregroundStyle(theme[attempt.reason == .limit ? .statusWaiting : .statusStopped])
                        handoff(attempt)
                    }
                }
            }
            .font(metrics.font(.caption))
        }
    }

    @ViewBuilder
    private func handoff(_ attempt: ChatEarlierAttempt) -> some View {
        if let taken = attempt.takenBy {
            Label { Text(verbatim: AgentLabels.name(for: taken.agent)) } icon: {
                WebIcon("arrow.right").webProfileSized(13)
            }
                .foregroundStyle(theme[.textTertiary])
        } else if let nextRun {
            Label {
                Text(verbatim: String(format: String(localized: "chat.orchestration.laterRun"), nextRun))
            } icon: {
                WebIcon("arrow.right").webProfileSized(13)
            }
            .foregroundStyle(theme[.textTertiary])
        } else {
            Text("chat.orchestration.notRetried").foregroundStyle(theme[.textTertiary])
        }
    }
}

struct ChatRetryOffer: View {
    private static let agents = ["claude", "codex"]

    let failed: [JobSnapshot]
    let context: ChatOrchestrationContext
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        if !failed.isEmpty, !context.busy {
            HStack(spacing: metrics.space(.s)) {
                WebIcon("arrow.counterclockwise").webProfileSized(13).foregroundStyle(theme[.textSecondary])
                Text(verbatim: question).foregroundStyle(theme[.textPrimary])
                Spacer(minLength: metrics.space(.s))
                ForEach(Self.agents, id: \.self) { agent in
                    Button {
                        context.send(ChatOrchestrationRuns.retryPrompt(failed, agent: agent))
                    } label: {
                        Label {
                            Text(verbatim: String(format: String(localized: "chat.orchestration.retryTo"),
                                                  AgentLabels.name(for: agent)))
                        } icon: {
                            AgentLogo(agent: agent, size: 13)
                        }
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                    .tint(Set(failed.map(\.agent)).contains(agent) ? nil : theme[.accent])
                }
            }
            .font(metrics.font(.caption))
            .padding(metrics.space(.s))
            .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
        }
    }

    private var question: String {
        let limited = failed.contains { ChatOrchestrationRuns.failureReason($0) == .limit }
        let reason = ChatFailureText.text(limited ? .limit : .error)
        return String(format: String(localized: "chat.orchestration.retryAsk"), failed.count, reason)
    }
}
