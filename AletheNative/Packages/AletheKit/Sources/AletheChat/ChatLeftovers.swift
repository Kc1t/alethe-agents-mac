import Foundation

struct ChatLeftovers {
    static let unreferencedAge: TimeInterval = 30 * 24 * 60 * 60

    let files: ChatFiles

    func attachmentsNamed(in messages: String) -> [String] {
        attachmentFiles().map(\.name).filter { name in
            messages.contains("/\(name)\"") || messages.contains("\\\\\(name)\"")
        }
    }

    func forget(_ id: String, named: [String]) -> Int {
        let scratch = files.scratchURL(for: id)
        if FileManager.default.fileExists(atPath: scratch.path), !scratchInUse(scratch) {
            try? FileManager.default.removeItem(at: scratch)
        }
        guard !named.isEmpty, let references = storeText() else { return 0 }
        return named.filter { name in
            !references.contains(name)
                && (try? FileManager.default.removeItem(at: files.attachmentsURL.appending(path: name))) != nil
        }.count
    }

    func sweep(now: Date) -> Int {
        let old = attachmentFiles().filter { file in
            let modified = try? file.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            return modified.map { now.timeIntervalSince($0) >= Self.unreferencedAge } ?? false
        }
        guard !old.isEmpty, let references = storeText() else { return 0 }
        return old.filter { file in
            !references.contains(file.name) && (try? FileManager.default.removeItem(at: file.url)) != nil
        }.count
    }

    private func scratchInUse(_ scratch: URL) -> Bool {
        let data: Data
        do {
            data = try Data(contentsOf: files.indexURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return false
        } catch {
            return true
        }
        guard let store = try? JSONDecoder().decode(ChatScratchIndex.self, from: data) else { return true }
        let folder = scratch.standardizedFileURL.pathComponents
        return store.conversations?.contains { entry in
            entry.cwd.map { URL(filePath: $0).standardizedFileURL.pathComponents.starts(with: folder) } ?? false
        } ?? false
    }

    private func attachmentFiles() -> [(url: URL, name: String)] {
        regularFiles(in: files.attachmentsURL).map { ($0, $0.lastPathComponent) }
    }

    private func regularFiles(in folder: URL) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        return urls.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
    }

    private func storeText() -> String? {
        var text = ""
        for url in [files.indexURL, files.backupURL] {
            guard let part = readText(url) else { return nil }
            text += part
        }
        let messages: [URL]
        do {
            messages = try FileManager.default.contentsOfDirectory(at: files.messagesURL,
                                                                   includingPropertiesForKeys: [.isRegularFileKey])
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return text
        } catch {
            return nil
        }
        for url in messages where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            guard let part = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            text += "\n" + part
        }
        return text
    }

    private func readText(_ url: URL) -> String? {
        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return ""
        } catch {
            return nil
        }
    }
}

private struct ChatScratchIndex: Decodable {
    struct Entry: Decodable {
        let cwd: String?
    }

    let conversations: [Entry]?
}
