import AletheChat
import AletheDesign
import AletheFiles
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ChatComposerState: Hashable {
    var busy: Bool
    var error: String?
    var focused: Bool
}

struct ChatComposerView: View {
    private static let suggestionLimit = 8

    let draftKey: String
    let folder: String
    let state: ChatComposerState
    let onSend: (String, [ChatAttachment]) -> Void
    let onStop: () -> Void
    var commands: [ChatSlashCommand] = []
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) var theme
    @Environment(\.metrics) var metrics
    @State var text = ""
    @State var selection: TextSelection?
    @State var slash = ChatSlashState()
    @State private var attachments: [ChatAttachment] = []
    @State private var files: [String] = []

    private var drafts: ChatDraftStore { environment.contentPanes.chats.drafts }

    private var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var caret: Int {
        guard let selection, case .selection(let range) = selection.indices else { return text.utf16.count }
        return min(range.upperBound.utf16Offset(in: text), text.utf16.count)
    }

    private var mention: ChatMention? { ChatMentions.mention(in: text, caret: caret) }

    private var suggestions: [String] {
        guard let mention else { return [] }
        return ChatMentions.rank(files, query: mention.query, limit: Self.suggestionLimit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            if let error = state.error {
                Text(verbatim: error)
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.statusStopped])
                    .accessibilityIdentifier("chat.error")
            }
            slashArea
            if !suggestions.isEmpty { ChatMentionList(files: suggestions, onPick: pick) }
            if !attachments.isEmpty { ChatAttachmentChips(attachments: attachments, onRemove: remove) }
            field
        }
        .padding(metrics.space(.m))
        .task(id: folder) { files = await ProjectFileList.files(in: URL(filePath: folder)) }
        .onAppear { text = drafts.text(for: draftKey) }
        .onChange(of: draftKey) { text = drafts.text(for: draftKey) }
        .onChange(of: text) {
            drafts.save(text, for: draftKey)
            slashTextChanged()
        }
        .dropDestination(for: URL.self) { urls, _ in
            add(urls)
            return true
        }
        .onPasteCommand(of: [.fileURL, .png, .tiff]) { _ in pasteFromBoard() }
    }

    private var field: some View {
        HStack(alignment: .bottom, spacing: metrics.space(.s)) {
            Button(action: chooseFiles) { Image(systemName: "paperclip") }
                .buttonStyle(.borderless)
                .help(Text("chat.attach"))
                .accessibilityLabel(Text("chat.attach"))
            TextField("chat.composer.placeholder", text: $text, selection: $selection, axis: .vertical)
                .textFieldStyle(.plain)
                .font(metrics.font(.body))
                .lineLimit(1...10)
                .onSubmit(send)
                .onKeyPress(keys: [.upArrow, .downArrow, .escape], action: slashKey)
                .accessibilityIdentifier("chat.composer")
            if state.busy {
                Button("chat.stop", action: onStop)
                    .keyboardShortcut(state.focused ? KeyboardShortcut(.escape, modifiers: []) : nil)
            }
            Button(action: send) { state.busy ? Text("chat.queue.add.button") : Text("chat.send") }
                .disabled(!canSend)
                .help(state.busy ? Text("chat.queue.add") : Text("chat.send"))
                .accessibilityIdentifier("chat.send")
        }
    }

    private func send() {
        if runSlash() { return }
        if let first = suggestions.first {
            pick(first)
            return
        }
        guard canSend else { return }
        onSend(text, attachments)
        text = ""
        attachments = []
    }

    private func pick(_ file: String) {
        guard let mention else { return }
        let edit = ChatMentions.insert(file, at: mention, in: text, caret: caret)
        text = edit.text
        selection = TextSelection(insertionPoint: String.Index(utf16Offset: edit.caret, in: edit.text))
    }

    private func add(_ urls: [URL]) {
        attachments = ChatAttachments.merge(attachments, urls.compactMap(ChatAttachments.info))
    }

    private func remove(_ attachment: ChatAttachment) {
        attachments.removeAll { $0.path == attachment.path }
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(filePath: folder)
        guard panel.runModal() == .OK else { return }
        add(panel.urls)
    }

    private func pasteFromBoard() {
        let board = NSPasteboard.general
        let urls = (board.pasteboardItems ?? []).compactMap { $0.string(forType: .fileURL).flatMap(URL.init(string:)) }
        if !urls.isEmpty {
            add(urls)
            return
        }
        let image = board.data(forType: .png) ?? board.data(forType: .tiff).flatMap(Self.png)
        guard let image, let files = environment.contentPanes.chats.attachmentFiles(environment) else { return }
        let now = (Date().timeIntervalSince1970 * 1_000).rounded()
        guard let saved = try? ChatAttachments.save(image, named: "pasted.png", in: files, at: now) else { return }
        attachments = ChatAttachments.merge(attachments, [saved])
    }

    private static func png(_ tiff: Data) -> Data? {
        NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    }
}
