import AletheChat
import AletheDesign
import SwiftUI

struct ChatOptionActions {
    var model: @MainActor (String) -> Void
    var effort: @MainActor (String) -> Void
    var mode: @MainActor (String) -> Void
}

struct ChatOptionBar: View {
    let conversation: ChatConversation
    let choices: ChatOptionChoices
    let actions: ChatOptionActions
    @Environment(\.metrics) private var metrics
    @Environment(\.chatBarWidth) private var barWidth

    var body: some View {
        ChatOptionMenu(heading: "chat.model.heading", selected: conversation.model, options: choices.models,
                       icon: .agent(conversation.agent), wide: true, onPick: actions.model)
            .accessibilityIdentifier("chat.model")
        if !choices.efforts.isEmpty {
            ChatOptionMenu(heading: "chat.effort.heading", selected: conversation.effort ?? "",
                           options: choices.efforts, icon: .gauge,
                           folded: barWidth <= metrics.size(ChatBarStage.second),
                           onPick: actions.effort)
                .accessibilityIdentifier("chat.effort")
        }
        ChatOptionMenu(heading: "chat.mode.heading", selected: conversation.permissionMode.rawValue,
                       options: choices.modes, icon: .dot(warns: conversation.permissionMode == .bypassPermissions),
                       folded: barWidth <= metrics.size(ChatBarStage.third), onPick: actions.mode)
            .accessibilityIdentifier("chat.mode")
    }
}

struct ChatContextMeter: View {
    private static let warnAt = 0.8

    let context: ChatContextUsage
    var onCompact: (@MainActor () -> Void)?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatBarWidth) private var barWidth
    @State private var hovering = false

    private var ratio: Double? {
        context.window.flatMap { $0 > 0 ? min(1, context.used / $0) : nil }
    }

    private var title: String {
        onCompact == nil ? detail : detail + " · " + String(localized: "chat.context.compact")
    }

    private var detail: String {
        guard let window = context.window else { return format("chat.context.used", ChatText.tokens(context.used)) }
        return format("chat.context.detail", ChatText.tokens(context.used), ChatText.tokens(window))
    }

    var body: some View {
        if let onCompact {
            Button(action: onCompact) { meter }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .help(Text(verbatim: title))
                .accessibilityLabel(Text(verbatim: title))
                .accessibilityIdentifier("chat.context")
        } else {
            meter
                .help(Text(verbatim: title))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: title))
        }
    }

    private var meter: some View {
        let lit = hovering && onCompact != nil
        let tone = theme[lit ? .fg : (ratio ?? 0) >= Self.warnAt ? .statusWaiting : .fgFaint]
        return HStack(spacing: metrics.size(5)) {
            ZStack {
                Circle().stroke(theme[.border], lineWidth: metrics.size(2))
                Circle().trim(from: 0, to: ratio ?? 0).stroke(tone, lineWidth: metrics.size(2))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: metrics.size(9), height: metrics.size(9))
            if barWidth > metrics.size(ChatBarStage.last) {
                Text(verbatim: ratio.map { "\(Int(($0 * 100).rounded()))%" } ?? ChatText.tokens(context.used))
                    .font(metrics.monoFont(size: 10.5))
            }
        }
        .foregroundStyle(tone)
        .padding(.horizontal, metrics.size(8))
        .frame(height: metrics.size(26))
        .background(theme[.panelHover].opacity(lit ? 1 : 0), in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
        .contentShape(Rectangle())
        .fixedSize()
    }
}

enum ChatOptionIcon {
    case agent(ChatAgent)
    case dot(warns: Bool)
    case gauge
}

struct ChatOptionMenu: View {
    let heading: LocalizedStringKey
    let selected: String
    let options: [ChatMenuOption]
    var icon: ChatOptionIcon?
    var folded = false
    var wide = false
    let onPick: @MainActor (String) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatBarWidth) private var barWidth

    private var current: String {
        options.first { $0.value == selected }?.label ?? selected
    }

    var body: some View {
        WebMenu {
            if metrics.isWebInterface { webOptions } else { nativeOptions }
        } label: {
            ChatPillBody(label: pill)
        }
        .menuStyle(.borderlessButton)
        .help(selected.isEmpty ? Text(heading) : Text(verbatim: current))
        .accessibilityLabel(Text(heading))
        .accessibilityValue(Text(verbatim: current))
    }

    private var pill: some View {
        HStack(spacing: metrics.size(6)) {
            iconView
            if !folded { (selected.isEmpty ? Text(heading) : Text(verbatim: current)).truncationMode(.tail) }
            if barWidth > metrics.size(ChatBarStage.chevron) {
                WebIcon("chevron.down").webProfileSized(11).foregroundStyle(theme[.fgFaint])
            }
        }
    }

    @ViewBuilder private var iconView: some View {
        if case .agent(let agent) = icon {
            AgentLogo(agent: agent.rawValue, size: 13)
        } else if case .dot(let warns) = icon {
            Circle().fill(theme[warns ? .statusWaiting : .statusStopped])
                .frame(width: metrics.size(6), height: metrics.size(6))
        } else if case .gauge = icon {
            WebIcon("gauge.medium").webProfileSized(13)
        }
    }

    private var webOptions: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(heading)
                .font(metrics.font(size: 10.5, weight: .semibold))
                .textCase(.uppercase)
                .tracking(metrics.size(0.6))
                .foregroundStyle(theme[.fgFaint])
                .padding(.horizontal, metrics.size(8))
                .padding(.top, metrics.size(8))
                .padding(.bottom, metrics.size(6))
            if options.count > 9 {
                ScrollView { rows }.webScrollStyle().frame(height: metrics.size(380))
            } else {
                rows
            }
        }
        .frame(width: metrics.size(wide ? 320 : 300) - metrics.size(12))
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(options) { option in
                Button { onPick(option.value) } label: {
                    HStack(spacing: metrics.size(10)) {
                        VStack(alignment: .leading, spacing: metrics.size(1)) {
                            Text(verbatim: option.label)
                                .font(metrics.font(size: 12.5, weight: .medium))
                                .foregroundStyle(theme[.fg])
                            if !option.detail.isEmpty {
                                Text(verbatim: option.detail)
                                    .font(metrics.font(size: 11))
                                    .foregroundStyle(theme[.fgFaint])
                                    .truncationMode(.tail)
                            }
                        }
                        Spacer(minLength: 0)
                        if option.value == selected { WebIcon("checkmark").webProfileSized(14) }
                    }
                }
                .help(Text(verbatim: option.detail))
            }
        }
    }

    private var nativeOptions: some View {
        Section(heading) {
            ForEach(options) { option in
                Toggle(isOn: Binding(get: { option.value == selected }, set: { _ in onPick(option.value) })) {
                    Text(verbatim: option.label)
                    if !option.detail.isEmpty { Text(verbatim: option.detail) }
                }
            }
        }
    }
}
