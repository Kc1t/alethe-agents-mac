import AletheChat
import AletheDesign
import AletheFiles
import SwiftUI

struct ChatComposerState: Hashable {
    var busy: Bool
    var focused: Bool
    var canSend = true
}

enum ChatMentionState {
    case closed
    case loading
    case open([String])
}

struct ChatComposerView<Options: View, Status: View, Queue: View>: View {
    private static var backTab: KeyEquivalent { "\u{19}" }

    let draftKey: String
    let folder: String
    let state: ChatComposerState
    let onSend: (String, [ChatAttachment]) -> Void
    let onStop: () -> Void
    let onCycleMode: () -> Void
    var commands: [ChatSlashCommand] = []
    var history: [String] = []
    var insert = ChatDraftInsert()
    @ViewBuilder let options: () -> Options
    @ViewBuilder let status: () -> Status
    @ViewBuilder let queue: () -> Queue
    @Environment(AppEnvironment.self) var environment
    @Environment(\.theme) var theme
    @Environment(\.metrics) var metrics
    @State var text = ""
    @State var selection: TextSelection?
    @State var slash = ChatSlashState()
    @State var browsing: ChatBrowsing?
    @State var recalling = false
    @State private var dropping = false
    @FocusState var focused: Bool
    @State var attachments: [ChatAttachment] = []
    @State private var files: [String]?

    private var drafts: ChatDraftStore { environment.contentPanes.chats.drafts }

    private var canSend: Bool {
        state.canSend
            && (!attachments.isEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var caret: Int {
        guard let selection, case .selection(let range) = selection.indices else { return text.utf16.count }
        return ChatMentions.caret(at: range.upperBound, in: text)
    }

    private var mention: ChatMention? { ChatMentions.mention(in: text, caret: caret) }

    var mentions: ChatMentionState {
        guard slash.dismissed != text, let mention else { return .closed }
        guard let files else { return .loading }
        return .open(ChatMentions.rank(files, query: mention.query))
    }

    var suggestions: [String] {
        if case .open(let files) = mentions { return files }
        return []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if dropping { dropStrip }
            ChatVoiceNote()
            queue()
            if !attachments.isEmpty {
                ChatAttachmentChips(attachments: attachments, onRemove: remove)
                    .padding([.horizontal, .top], metrics.size(10))
            }
            field
            bar
        }
        .modifier(ChatCard(stroke: strokeToken, dashed: dropping))
        .overlay(alignment: .top) {
            popup
                .frame(maxWidth: .infinity)
                .alignmentGuide(.top) { $0[.bottom] + metrics.size(8) }
        }
        .task(id: folder) { files = await ProjectFileList.files(in: URL(filePath: folder)) }
        .onAppear {
            text = drafts.text(for: draftKey)
            attachments = drafts.attachments(for: draftKey)
            if state.focused { focused = true }
        }
        .onChange(of: state.focused) { if state.focused { focused = true } }
        .onChange(of: draftKey) {
            selection = nil
            text = drafts.text(for: draftKey)
            attachments = drafts.attachments(for: draftKey)
            browsing = nil
        }
        .onChange(of: insert) {
            text = insert.text
            selection = TextSelection(insertionPoint: text.endIndex)
            focused = true
        }
        .onChange(of: text) {
            drafts.save(text, for: draftKey)
            if !recalling { browsing = nil }
            recalling = false
            slashTextChanged()
        }
        .onChange(of: attachments) { drafts.save(attachments, for: draftKey) }
        .dropDestination(for: URL.self) { urls, _ in
            add(urls)
            return true
        } isTargeted: { dropping = $0 }
        .onPasteCommand(of: [.fileURL, .png, .tiff]) { _ in pasteFromBoard() }
    }

    private var shell: Bool { ChatShell.inShellMode(text) }

    private var strokeToken: ThemeToken {
        if dropping { return .fgFaint }
        if shell { return .statusWorking }
        return focused ? .borderStrong : .bgElevated
    }

    private var dropStrip: some View {
        HStack(spacing: metrics.size(8)) {
            WebIcon("paperclip").webProfileSized(14)
            Text("chat.attach.drop").font(metrics.font(size: 12.5, weight: .medium))
            Text("chat.attach.dropHint").font(metrics.font(size: 11.5)).foregroundStyle(theme[.fgFaint])
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme[.fg])
        .padding(.horizontal, metrics.size(10))
        .padding(.vertical, metrics.size(8))
        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .padding([.horizontal, .top], metrics.size(8))
    }

    private var placeholder: LocalizedStringKey {
        let phase = environment.dictation.machine.phase
        guard focused, environment.dictation.settings.enabled else { return "chat.composer.placeholder" }
        if phase == .listening { return "chat.voice.listening" }
        return phase == .finishing ? "chat.voice.transcribing" : "chat.composer.placeholder"
    }

    private var field: some View {
        TextField("", text: $text, selection: $selection, axis: .vertical)
            .textFieldStyle(.plain)
            .font(shell ? metrics.monoFont(size: 14) : metrics.font(size: 14))
            .foregroundStyle(theme[.fg])
            .lineSpacing(metrics.size(4))
            .lineLimit(1...10)
            .background(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .foregroundStyle(theme[.textQuaternary])
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityHidden(true)
                }
            }
            .focused($focused)
            .onSubmit(send)
            .onKeyPress(keys: [.upArrow, .downArrow, .escape], action: slashKey)
            .onKeyPress(.return, phases: .down) { press in
                guard press.modifiers.contains(.shift) else { return .ignored }
                insertNewline()
                return .handled
            }
            .onKeyPress(keys: [.tab, Self.backTab], phases: .down) { press in
                if press.key == Self.backTab || press.modifiers.contains(.shift), text.isEmpty {
                    onCycleMode()
                    return .handled
                }
                return runSlashOrMention() ? .handled : .ignored
            }
            .accessibilityLabel(Text("chat.composer.placeholder"))
            .accessibilityIdentifier("chat.composer")
            .padding(.horizontal, metrics.size(14))
            .padding(.top, metrics.size(12))
            .padding(.bottom, metrics.size(6))
            .frame(minHeight: metrics.size(46), alignment: .top)
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
    }

    private var bar: some View {
        HStack(spacing: metrics.size(4)) {
            Button(action: chooseFiles) { WebIcon("paperclip").webProfileSized(14) }
                .buttonStyle(ChatPillStyle())
                .help(Text("chat.attach"))
                .accessibilityLabel(Text("chat.attach"))
            ChatMicButton { focused = true }
            options()
            Spacer(minLength: 0)
            status()
            if state.busy, canSend {
                ChatSendButton(kind: .queue, action: send).accessibilityIdentifier("chat.send")
            }
            if state.busy {
                ChatSendButton(kind: .stop, action: onStop)
                    .keyboardShortcut(state.focused ? KeyboardShortcut(.escape, modifiers: []) : nil)
                    .accessibilityIdentifier("chat.stop")
            } else {
                ChatSendButton(kind: .send, action: send)
                    .disabled(!canSend)
                    .accessibilityIdentifier("chat.send")
            }
        }
        .padding(.top, metrics.size(6))
        .padding([.horizontal, .bottom], metrics.size(8))
    }

    private func insertNewline() {
        let index = String.Index(utf16Offset: caret, in: text)
        let offset = caret + 1
        text.insert("\n", at: index)
        selection = TextSelection(insertionPoint: String.Index(utf16Offset: offset, in: text))
    }

    private func runSlashOrMention() -> Bool {
        if slashList.isOpen { return runSlash() }
        guard !suggestions.isEmpty else { return false }
        pick(suggestions[min(slash.selected, suggestions.count - 1)])
        return true
    }

    private func send() {
        if runSlash() || runSlashOrMention() { return }
        guard canSend else { return }
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let sending = shell ? [] : attachments
        onSend(typed.isEmpty ? String(localized: "chat.attach.defaultPrompt") : text, sending)
        browsing = nil
        clear()
        if !sending.isEmpty { attachments = [] }
    }

    func clear() {
        selection = nil
        text = ""
    }

    func pick(_ file: String) {
        guard let mention else { return }
        let edit = ChatMentions.insert(file, at: mention, in: text, caret: caret)
        text = edit.text
        selection = TextSelection(insertionPoint: String.Index(utf16Offset: edit.caret, in: edit.text))
    }
}
