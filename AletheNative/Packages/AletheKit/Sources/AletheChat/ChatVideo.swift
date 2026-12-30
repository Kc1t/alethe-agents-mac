import Foundation

public struct ChatVideo: Hashable, Sendable, Identifiable {
    public static let limit = 3
    private static let youtubeHosts: Set<String> = ["youtube.com", "youtube-nocookie.com"]
    private static let youtubeFolders: Set<String> = ["shorts", "embed", "live", "v"]
    private static let hostPrefixes = ["www.", "m.", "music."]

    public var provider: String
    public var url: URL
    public var embed: URL
    public var thumbnail: URL?

    public var id: URL { embed }

    public static func videos(in text: String) -> [ChatVideo] {
        var found: [ChatVideo] = []
        for part in ChatMedia.splitLinks(text) where found.count < limit {
            guard let link = part.link, let video = ChatVideo(link),
                  !found.contains(where: { $0.embed == video.embed }) else { continue }
            found.append(video)
        }
        return found
    }

    public init?(_ url: URL) {
        guard ChatMedia.isRemote(url), let address = Self.address(url) else { return nil }
        guard let embed = URL(string: address.embed) else { return nil }
        self.url = url
        self.embed = embed
        provider = address.provider
        thumbnail = address.thumbnail.flatMap { URL(string: $0) }
    }

    private struct Address {
        var provider: String
        var embed: String
        var thumbnail: String?
    }

    private static func address(_ url: URL) -> Address? {
        var host = url.host()?.lowercased() ?? ""
        if let prefix = hostPrefixes.first(where: host.hasPrefix) { host.removeFirst(prefix.count) }
        let path = url.path(percentEncoded: false).split(separator: "/").map(String.init)
        if let id = youtubeId(host: host, path: path, url: url) {
            let start = startSeconds(url)
            let tail = start > 0 ? "&start=\(start)" : ""
            return Address(provider: "YouTube", embed: "https://www.youtube-nocookie.com/embed/\(id)?autoplay=1" + tail,
                           thumbnail: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
        }
        if host == "vimeo.com", let id = path.first, id.wholeMatch(of: /\d{5,}/) != nil {
            return Address(provider: "Vimeo", embed: "https://player.vimeo.com/video/\(id)?autoplay=1")
        }
        if host == "loom.com", path.count > 1, path[0] == "share" || path[0] == "embed",
           path[1].wholeMatch(of: /[\da-f]{16,}/) != nil {
            return Address(provider: "Loom", embed: "https://www.loom.com/embed/\(path[1])?autoplay=1")
        }
        return nil
    }

    private static func youtubeId(host: String, path: [String], url: URL) -> String? {
        var id: String?
        if host == "youtu.be" {
            id = path.first
        } else if youtubeHosts.contains(host), path.first == "watch" {
            id = query("v", url)
        } else if youtubeHosts.contains(host), path.count > 1, youtubeFolders.contains(path[0]) {
            id = path[1]
        }
        return id.flatMap { $0.wholeMatch(of: /[\w\-]{6,20}/) == nil ? nil : $0 }
    }

    private static func query(_ name: String, _ url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }

    private static func startSeconds(_ url: URL) -> Int {
        guard let value = query("t", url) ?? query("start", url),
              let match = value.wholeMatch(of: /(?:(\d{1,6})h)?(?:(\d{1,6})m)?(?:(\d{1,6})s?)?/) else { return 0 }
        let parts = [match.1, match.2, match.3].map { $0.flatMap { Int($0) } ?? 0 }
        return parts[0] * 3_600 + parts[1] * 60 + parts[2]
    }
}
