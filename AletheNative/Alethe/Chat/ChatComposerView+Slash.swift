import AletheChat
import AletheDesign
import SwiftUI

struct ChatSlashState: Hashable {
    var selected = 0
    var dismissed: String?
}

struct ChatBrowsing: Hashable {
    var index: Int
    var draft: String
}

extension ChatComposerView {
    var slashList: ChatSlashList {
        slash.dismissed == text ? ChatSlashList(text: "", commands: []) : ChatSlashList(text: text, commands: commands)
    }

    @ViewBuilder
    var popup: some View {
        let list = slashList
        if list.isOpen {
            ChatSlashMenu(list: list, selected: min(slash.selected, max(0, list.choices.count - 1)),
                          onSelect: { slash.selected = $0 }, onPick: pickSlash)
        } else if case .loading = mentions {
            ChatPopupNote(text: "chat.mention.loading")
        } else if case .open(let files) = mentions {
            if files.isEmpty {
                ChatPopupNote(text: "chat.mention.empty")
            } else {
                ChatMentionList(files: files, selected: min(slash.selected, files.count - 1),
                                onSelect: { slash.selected = $0 }, onPick: pick)
            }
        }
    }

    private var popupCount: Int {
        let list = slashList
        return list.isOpen ? list.choices.count : suggestions.count
    }

    private var popupShows: Bool {
        if case .closed = mentions { return slashList.isOpen }
        return true
    }

    func slashKey(_ press: KeyPress) -> KeyPress.Result {
        if press.key == .escape {
            guard popupShows else { return .ignored }
            slash.dismissed = text
            return .handled
        }
        let count = popupCount
        guard count > 0 else {
            guard press.modifiers.isDisjoint(with: [.shift, .command, .option, .control]) else { return .ignored }
            return recall(press.key == .upArrow ? -1 : 1) ? .handled : .ignored
        }
        let step = press.key == .upArrow ? count - 1 : 1
        slash.selected = (min(slash.selected, count - 1) + step) % count
        return .handled
    }

    private func recall(_ step: Int) -> Bool {
        let split = String.Index(utf16Offset: caret, in: text)
        let blocked = step < 0 ? text[..<split].contains("\n") : text[split...].contains("\n")
        guard !blocked, !history.isEmpty, step < 0 || browsing != nil else { return false }
        let from = browsing?.index ?? history.count
        let index = from + step
        guard index >= 0 else { return false }
        let draft = browsing?.draft ?? text
        recalling = true
        if index >= history.count {
            text = draft
            browsing = nil
        } else {
            text = history[index]
            browsing = ChatBrowsing(index: index, draft: draft)
        }
        selection = TextSelection(insertionPoint: text.endIndex)
        return true
    }

    func slashTextChanged() {
        slash.selected = 0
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
        run(call.value)
        clear()
        return true
    }

    func pickSlash(_ choice: ChatSlashChoice) {
        if case .option(let command, let option) = choice {
            command.run?(option.value)
            clear()
            return
        }
        guard case .command(let command) = choice else { return }
        if command.runsAtOnce, let run = command.run {
            run("")
            clear()
            return
        }
        text = command.insert ?? "/\(command.name) "
        selection = TextSelection(insertionPoint: text.endIndex)
    }
}
