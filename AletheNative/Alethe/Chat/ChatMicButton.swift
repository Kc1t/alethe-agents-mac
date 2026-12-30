import AletheDesign
import AletheFoundation
import SwiftUI

struct ChatMicButton: View {
    let onStart: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatBarWidth) private var barWidth

    private var dictation: DictationController { environment.dictation }
    private var phase: DictationMachine.Phase { dictation.machine.phase }
    private var listening: Bool { phase == .listening }
    private var working: Bool { phase == .starting || phase == .finishing }

    var body: some View {
        if dictation.settings.enabled, barWidth > metrics.size(ChatBarStage.second) {
            let label: LocalizedStringKey = listening ? "chat.voice.stop" : "chat.voice.start"
            Button(action: toggle) { icon }
                .buttonStyle(ChatPillStyle())
                .overlay {
                    if listening {
                        RoundedRectangle(cornerRadius: metrics.size(6))
                            .strokeBorder(theme[.statusOfflineSoft], lineWidth: metrics.size(2))
                    }
                }
                .disabled(working)
                .help(Text(label))
                .accessibilityLabel(Text(label))
                .accessibilityIdentifier("chat.mic")
        }
    }

    @ViewBuilder private var icon: some View {
        if working {
            AletheActivitySpinner(.fgMuted)
        } else if listening {
            WebIcon("stop").webProfileSized(11).foregroundStyle(theme[.statusOffline])
        } else {
            WebIcon("mic").webProfileSized(14)
        }
    }

    private func toggle() {
        guard !listening else {
            dictation.toggle()
            return
        }
        onStart()
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            dictation.toggle()
        }
    }
}

struct ChatVoiceNote: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var failed: Bool {
        if case .failed = environment.dictation.machine.phase { return environment.dictation.settings.enabled }
        return false
    }

    var body: some View {
        if failed {
            HStack(spacing: metrics.size(8)) {
                WebIcon("mic").webProfileSized(13)
                Text("chat.voice.failed")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { environment.dictation.dismissFailure() } label: { WebIcon("xmark").webProfileSized(11) }
                    .buttonStyle(ChatIconButtonStyle(width: 18, height: 18, radius: 4))
                    .accessibilityLabel(Text("dictation.dismiss"))
            }
            .font(metrics.font(size: 12))
            .foregroundStyle(theme[.fgMuted])
            .padding(.horizontal, metrics.size(10))
            .padding(.vertical, metrics.size(7))
            .modifier(ChatCard(radius: metrics.radius(.md), fill: .bgSunken))
            .padding(.top, metrics.size(8))
            .padding(.horizontal, metrics.size(10))
            .accessibilityIdentifier("chat.voice.note")
        }
    }
}
