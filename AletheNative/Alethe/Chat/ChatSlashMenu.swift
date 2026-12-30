import AletheChat
import AletheDesign
import SwiftUI

struct ChatSlashCommand: Identifiable {
    var name: String
    var aliases: [String] = []
    var detail: String
    var hint: String?
    var options: [ChatMenuOption] = []
    var insert: String?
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
    let selected: Int
    let onSelect: (Int) -> Void
    let onPick: (ChatSlashChoice) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        let choices = list.choices
        ChatPopupList(count: choices.count, selected: selected) {
            if choices.isEmpty {
                Text(list.command == nil ? LocalizedStringKey("chat.slash.empty") : "chat.slash.noOption")
                    .font(metrics.font(size: 12))
                    .foregroundStyle(theme[.fgFaint])
                    .padding(metrics.size(6))
            }
            ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                row(choice, marked: index == selected, onHover: { onSelect(index) }).id(index)
            }
        }
        .accessibilityIdentifier("chat.slash")
    }

    @ViewBuilder
    private func row(_ choice: ChatSlashChoice, marked: Bool, onHover: @escaping () -> Void) -> some View {
        if case .option(_, let option) = choice {
            ChatPopupRow(title: option.label, detail: option.detail, marked: marked, onHover: onHover) {
                onPick(choice)
            }
        } else if case .command(let command) = choice {
            ChatPopupRow(title: (command.insert == nil ? "/" : "$") + command.name, hint: command.hint ?? "",
                         detail: command.detail, marked: marked,
                         onHover: onHover) { onPick(choice) }
        }
    }
}
