import AletheFoundation
import Foundation

public struct ChatLinkedPart: Hashable, Sendable {
    public var text: String
    public var link: URL?

    public init(text: String, link: URL? = nil) {
        self.text = text
        self.link = link
    }
}

public enum ChatMedia {
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "avif"]
    private static let trailingPunctuation = CharacterSet(charactersIn: ".,;:!?")
    private static let urlStop = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "<>()\"'`]"))

    public static func isImagePath(_ path: String) -> Bool {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? trimmed
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return false }
        return imageExtensions.contains(name[name.index(after: dot)...].lowercased())
    }

    public static func isRemote(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased()
        return scheme == "http" || scheme == "https"
    }

    public static func isImageURL(_ url: URL) -> Bool {
        isRemote(url) && isImagePath(url.path(percentEncoded: false))
    }

    public static func localPath(_ url: URL, cwd: String) -> String {
        let path = url.isFileURL ? url.path(percentEncoded: false)
            : (url.absoluteString.removingPercentEncoding ?? url.absoluteString)
        return localPath(path, cwd: cwd)
    }

    public static func localPath(_ path: String, cwd: String) -> String {
        guard !path.hasPrefix("/"), !cwd.isEmpty else { return path }
        return URL(filePath: cwd).appending(path: path).standardizedFileURL.path(percentEncoded: false)
    }

    public static func relativePath(_ path: String, cwd: String) -> String {
        let base = cwd.hasSuffix("/") ? String(cwd.dropLast()) : cwd
        guard !base.isEmpty, path.lowercased().hasPrefix(base.lowercased() + "/") else { return path }
        return String(path.dropFirst(base.count + 1))
    }

    public static func toolImage(_ tool: ChatToolBlock) -> String? {
        guard tool.name == "Read" || tool.name == "Write",
              tool.isError != true, tool.endedAt != nil,
              let path = tool.input["file_path"]?.stringValue ?? tool.input["notebook_path"]?.stringValue,
              !path.isEmpty, isImagePath(path) else { return nil }
        return path
    }

    public static func splitLinks(_ text: String) -> [ChatLinkedPart] {
        var parts: [ChatLinkedPart] = []
        var plain = ""
        var rest = text[...]
        while let start = nextLink(in: rest) {
            plain += rest[rest.startIndex..<start]
            let tail = rest[start...]
            let end = tail.unicodeScalars.firstIndex { urlStop.contains($0) } ?? tail.endIndex
            let candidate = String(tail[tail.startIndex..<end])
            var href = candidate
            while let last = href.unicodeScalars.last, trailingPunctuation.contains(last) { href.removeLast() }
            let link = URL(string: href)
            if href.count > schemeLength(href), let link {
                if !plain.isEmpty { parts.append(ChatLinkedPart(text: plain)) }
                plain = ""
                parts.append(ChatLinkedPart(text: href, link: link))
                rest = tail[tail.index(tail.startIndex, offsetBy: href.count)...]
            } else {
                plain += candidate
                rest = tail[end...]
            }
        }
        plain += rest
        if !plain.isEmpty { parts.append(ChatLinkedPart(text: plain)) }
        return parts
    }

    private static func nextLink(in text: Substring) -> Substring.Index? {
        let http = text.range(of: "http://", options: .caseInsensitive)?.lowerBound
        let https = text.range(of: "https://", options: .caseInsensitive)?.lowerBound
        return [http, https].compactMap(\.self).min()
    }

    private static func schemeLength(_ href: String) -> Int {
        href.lowercased().hasPrefix("https://") ? 8 : 7
    }
}
