import AletheChat
import AppKit
import UniformTypeIdentifiers

extension ChatComposerView {
    func add(_ urls: [URL]) {
        attachments = ChatAttachments.merge(attachments, urls.compactMap(ChatAttachments.info))
    }

    func remove(_ attachment: ChatAttachment) {
        attachments.removeAll { $0.path == attachment.path }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(filePath: folder)
        guard panel.runModal() == .OK else { return }
        add(panel.urls)
    }

    func pasteFromBoard() {
        let board = NSPasteboard.general
        let urls = (board.pasteboardItems ?? []).compactMap { $0.string(forType: .fileURL).flatMap(URL.init(string:)) }
        if !urls.isEmpty {
            add(urls)
            return
        }
        let image = board.data(forType: .png) ?? board.data(forType: .tiff).flatMap(Self.png)
        guard let image, let files = environment.contentPanes.chats.attachmentFiles(environment) else { return }
        guard image.count <= ChatAttachments.maxPasteBytes else {
            let limit = ChatAttachments.formatSize(Double(ChatAttachments.maxPasteBytes))
            warn(format("chat.attach.tooLarge", String(localized: "chat.media.image"), limit))
            return
        }
        let now = (Date().timeIntervalSince1970 * 1_000).rounded()
        do {
            let saved = try ChatAttachments.save(image, named: "pasted.png", in: files, at: now)
            attachments = ChatAttachments.merge(attachments, [saved])
        } catch {
            warn(String(localized: "chat.attach.failed"), error.localizedDescription)
        }
    }

    private func warn(_ title: String, _ body: String = "") {
        environment.notifier.post(title: title, body: body)
    }

    private static func png(_ tiff: Data) -> Data? {
        NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    }
}
