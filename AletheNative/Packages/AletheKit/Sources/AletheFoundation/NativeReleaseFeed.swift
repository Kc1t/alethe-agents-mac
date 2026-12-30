import Foundation

public enum NativeReleaseFeed {
    public struct InvalidResponse: Error {
        public init() {}
    }

    public static let repository = "Kc1t/alethe-agents-mac"
    static let repositoryAfterTransfer = "aletheagents/alethe-agents-mac"
    static let trustedRepositories = [repository, repositoryAfterTransfer]
    static let endpoint = "https://api.github.com/repos/\(repository)/releases?per_page=20"

    public static func load(session: URLSession = .shared) async throws -> [NativeRelease] {
        guard let url = URL(string: endpoint) else { throw InvalidResponse() }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw InvalidResponse() }
        return try releases(in: data)
    }

    public static func update(from installed: String, in releases: [NativeRelease]) -> NativeRelease? {
        guard let current = NativeVersion(installed) else { return nil }
        return releases.filter { current < $0.version }.max { $0.version < $1.version }
    }

    public static func older(than installed: String, in releases: [NativeRelease]) -> [NativeRelease] {
        guard let current = NativeVersion(installed) else { return [] }
        return releases.filter { $0.version < current }.sorted { $1.version < $0.version }
    }

    static func releases(in data: Data) throws -> [NativeRelease] {
        try JSONDecoder().decode([Entry].self, from: data)
            .compactMap(\.release)
            .sorted { $1.version < $0.version }
    }

    static func isTrusted(_ url: URL, under folder: String) -> Bool {
        url.scheme == "https" && url.host == "github.com"
            && trustedRepositories.contains { url.path.hasPrefix("/\($0)/releases/\(folder)/") }
    }
}

extension NativeReleaseFeed {
    private struct Entry: Decodable {
        let tagName: String
        let htmlURL: URL
        let draft: Bool
        let prerelease: Bool
        let body: String?
        let publishedAt: String?
        let assets: [Asset]

        private enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case draft
            case prerelease
            case body
            case publishedAt = "published_at"
            case assets
        }

        var release: NativeRelease? {
            guard !draft, !prerelease, let version = NativeVersion(tagName), isTrusted(htmlURL, under: "tag"),
                  let installer = assets.first(where: \.isInstaller)?.browserDownloadURL else { return nil }
            return NativeRelease(tag: tagName, version: version, page: htmlURL, installer: installer,
                                 notes: body ?? "",
                                 published: publishedAt.flatMap { try? Date($0, strategy: .iso8601) })
        }
    }

    private struct Asset: Decodable {
        let name: String
        let browserDownloadURL: URL

        private enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }

        var isInstaller: Bool { name.hasSuffix(".dmg") && isTrusted(browserDownloadURL, under: "download") }
    }
}
