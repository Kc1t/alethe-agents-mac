import AletheChat
import AletheDesign
import SwiftUI

struct ChatSlashCommand: Identifiable {
    var name: String
    var aliases: [String] = []
    var detail: String
    var hint: String?
    var options: [ChatMenuOption] = []
    var run: (@MainActor (String) -> Void)?

    var id: String { name }

    var names: [String] { [name] + aliases }

    var runsAtOnce: Bool { run != nil && options.isEmpty && hint == nil }
}

enum ChatSlashChoice {
    case command(ChatSlashCommand)
    case option(ChatSlashCommand, ChatMenuOption)
}

struct ChatSlashList {
    var querying = false
    var commands: [ChatSlashCommand] = []
    var command: ChatSlashCommand?
    var options: [ChatMenuOption] = []

    var choices: [ChatSlashChoice] {
        guard let command else { return commands.map(ChatSlashChoice.command) }
        return options.map { ChatSlashChoice.option(command, $0) }
    }

    func choice(at index: Int) -> ChatSlashChoice? {
        let all = choices
        return all.indices.contains(index) ? all[index] : all.first
    }

    init(text: String, commands all: [ChatSlashCommand]) {
        if let query = ChatSlash.query(text), !all.isEmpty {
            querying = true
            commands = ChatSlash.match(all, query, names: \.names)
            return
        }
        guard let argument = ChatSlash.argument(text),
              let found = ChatSlash.find(all, argument.name, names: \.names), !found.options.isEmpty else { return }
        command = found
        options = ChatOptions.match(found.options, argument.value)
    }

    var isOpen: Bool { querying || command != nil }
}

struct ChatSlashMenu: View {
    let list: ChatSlashList
    var selected = 0
    let onPick: (ChatSlashChoice) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let command = list.command {
                if list.options.isEmpty { empty("chat.slash.noOption") }
                ForEach(Array(list.options.enumerated()), id: \.element.id) { index, option in
                    row(title: option.label, detail: option.detail, marked: index == selected) {
                        onPick(.option(command, option))
                    }
                }
            } else {
                if list.commands.isEmpty { empty("chat.slash.empty") }
                ForEach(Array(list.commands.enumerated()), id: \.element.id) { index, command in
                    row(title: "/" + command.name + (command.hint.map { " " + $0 } ?? ""), detail: command.detail,
                        marked: index == selected) {
                        onPick(.command(command))
                    }
                }
            }
        }
        .padding(.vertical, metrics.space(.xs))
        .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).strokeBorder(theme[.border]))
        .accessibilityIdentifier("chat.slash")
    }

    private func empty(_ key: LocalizedStringKey) -> some View {
        Text(key)
            .font(metrics.font(.caption))
            .foregroundStyle(theme[.textTertiary])
            .padding(.horizontal, metrics.space(.m))
            .padding(.vertical, metrics.space(.xs))
    }

    private func row(title: String, detail: String, marked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: metrics.space(.m)) {
                Text(verbatim: title)
                    .font(metrics.font(.footnote).weight(.medium))
                    .foregroundStyle(theme[.textPrimary])
                Text(verbatim: detail)
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textTertiary])
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, metrics.space(.m))
            .padding(.vertical, metrics.space(.xs))
            .background(theme[.panelHover].opacity(marked ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
