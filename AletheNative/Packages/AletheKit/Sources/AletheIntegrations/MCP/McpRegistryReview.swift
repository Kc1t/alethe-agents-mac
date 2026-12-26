import Foundation

public struct McpRegistryReview: Hashable, Sendable {
    public static let openableSchemes: Set<String> = ["http", "https"]

    public var origin: String
    public var title: String
    public var version: String
    public var repository: URL?
    public var acknowledged = false

    public init(entry: McpCatalogEntry) {
        origin = entry.id
        title = entry.title
        version = entry.version
        repository = entry.repositoryUrl.flatMap(Self.openableURL)
    }

    public var allowsSaving: Bool { acknowledged }

    public static func openableURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = URL(string: trimmed)?.scheme == nil ? "https://" + trimmed : trimmed
        guard let url = URL(string: address),
              let scheme = url.scheme?.lowercased(), openableSchemes.contains(scheme),
              let host = url.host(), !host.isEmpty else { return nil }
        return url
    }
}
