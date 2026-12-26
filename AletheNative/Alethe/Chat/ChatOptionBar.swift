import AletheChat
import AletheDesign
import SwiftUI

struct ChatOptionActions {
    var model: @MainActor (String) -> Void
    var effort: @MainActor (String) -> Void
    var mode: @MainActor (String) -> Void
    var tools: @MainActor () -> Void
}

struct ChatOptionBar: View {
    let conversation: ChatConversation
    let choices: ChatOptionChoices
    let actions: ChatOptionActions
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        HStack(spacing: metrics.space(.s)) {
            ChatOptionMenu(heading: "chat.model.heading", selected: conversation.model, options: choices.models,
                           onPick: actions.model)
                .accessibilityIdentifier("chat.model")
            if !choices.efforts.isEmpty {
                ChatOptionMenu(heading: "chat.effort.heading", selected: conversation.effort ?? "",
                               options: choices.efforts, onPick: actions.effort)
                    .accessibilityIdentifier("chat.effort")
            }
            ChatOptionMenu(heading: "chat.mode.heading", selected: conversation.permissionMode.rawValue,
                           options: choices.modes, onPick: actions.mode)
                .accessibilityIdentifier("chat.mode")
            Spacer(minLength: 0)
            Button(action: actions.tools) { Image(systemName: "puzzlepiece.extension") }
                .buttonStyle(.borderless)
                .foregroundStyle(theme[.textTertiary])
                .help(Text("chat.tools.mcp"))
                .accessibilityLabel(Text("chat.tools.mcp"))
                .accessibilityIdentifier("chat.tools")
        }
        .font(metrics.font(.caption))
        .padding(.horizontal, metrics.space(.m))
        .padding(.bottom, metrics.space(.s))
    }
}

struct ChatOptionMenu: View {
    let heading: LocalizedStringKey
    let selected: String
    let options: [ChatMenuOption]
    let onPick: @MainActor (String) -> Void
    @Environment(\.theme) private var theme

    private var current: String {
        options.first { $0.value == selected }?.label ?? selected
    }

    var body: some View {
        Menu {
            Section(heading) {
                ForEach(options) { option in
                    Toggle(isOn: Binding(get: { option.value == selected }, set: { _ in onPick(option.value) })) {
                        Text(verbatim: option.label)
                        if !option.detail.isEmpty { Text(verbatim: option.detail) }
                    }
                }
            }
        } label: {
            Text(verbatim: current)
                .foregroundStyle(theme[.textSecondary])
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel(Text(heading))
    }
}
