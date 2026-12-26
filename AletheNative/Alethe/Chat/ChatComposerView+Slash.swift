import AletheChat
import AletheDesign
import SwiftUI

struct ChatShellModeHint: View {
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        Label("chat.shell.mode", systemImage: "terminal")
            .font(metrics.font(.caption))
            .foregroundStyle(theme[.textTertiary])
            .accessibilityIdentifier("chat.shellMode")
    }
}

struct ChatSlashState: Hashable {
    var selected = 0
    var dismissed: String?
    var notice: String?
}

extension ChatComposerView {
    var slashList: ChatSlashList {
        slash.dismissed == text ? ChatSlashList(text: "", commands: []) : ChatSlashList(text: text, commands: commands)
    }

    @ViewBuilder
    var slashArea: some View {
        let list = slashList
        if list.isOpen { ChatSlashMenu(list: list, selected: slash.selected, onPick: pickSlash) }
        if let notice = slash.notice {
            Text(verbatim: notice)
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.statusWaiting])
                .accessibilityIdentifier("chat.slash.notice")
        }
        if ChatShell.inShellMode(text) { ChatShellModeHint() }
    }

    func slashKey(_ press: KeyPress) -> KeyPress.Result {
        let list = slashList
        guard list.isOpen else { return .ignored }
        if press.key == .escape {
            slash.dismissed = text
            return .handled
        }
        let count = list.choices.count
        guard count > 0 else { return .handled }
        let step = press.key == .upArrow ? count - 1 : 1
        slash.selected = (min(slash.selected, count - 1) + step) % count
        return .handled
    }

    func slashTextChanged() {
        slash.selected = 0
        slash.notice = nil
        if slash.dismissed != text { slash.dismissed = nil }
    }

    func runSlash() -> Bool {
        let list = slashList
        if list.isOpen, let choice = list.choice(at: slash.selected) {
            pickSlash(choice)
            return true
        }
        guard let call = ChatSlash.call(text), let command = ChatSlash.find(commands, call.name, names: \.names),
              let run = command.run else { return false }
        if !command.options.isEmpty, ChatOptions.pick(command.options, call.value) == nil {
            slash.notice = String(format: String(localized: "chat.slash.noMatch"), call.value, command.name)
            return true
        }
        run(call.value)
        text = ""
        return true
    }

    func pickSlash(_ choice: ChatSlashChoice) {
        if case .option(let command, let option) = choice {
            command.run?(option.value)
            text = ""
            return
        }
        guard case .command(let command) = choice else { return }
        if command.runsAtOnce, let run = command.run {
            run("")
            text = ""
            return
        }
        text = "/\(command.name) "
        selection = TextSelection(insertionPoint: text.endIndex)
    }
}
