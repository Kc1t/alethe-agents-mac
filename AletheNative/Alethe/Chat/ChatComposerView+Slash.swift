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

extension ChatComposerView {
    var slashList: ChatSlashList { ChatSlashList(text: text, commands: commands) }

    @ViewBuilder
    var slashArea: some View {
        let list = slashList
        if list.isOpen { ChatSlashMenu(list: list, onPick: pickSlash) }
        if ChatShell.inShellMode(text) { ChatShellModeHint() }
    }

    func runSlash() -> Bool {
        let list = slashList
        if list.isOpen, let first = list.first {
            pickSlash(first)
            return true
        }
        guard let call = ChatSlash.call(text), let command = ChatSlash.find(commands, call.name, names: \.names),
              let run = command.run else { return false }
        if !command.options.isEmpty, ChatOptions.pick(command.options, call.value) == nil { return true }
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
