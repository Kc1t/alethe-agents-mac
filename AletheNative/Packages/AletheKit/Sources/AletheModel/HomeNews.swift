public enum HomeNews {
    public struct Highlight: Sendable, Equatable {
        public let title: String
        public let detail: String?

        public init(title: String, detail: String? = nil) {
            self.title = title
            self.detail = detail
        }
    }

    public static func isUnopened(version: String, openedVersion: String, hasProjects: Bool) -> Bool {
        hasProjects && !version.isEmpty && version != openedVersion
    }

    public static func items(highlights: [Highlight], notes: [String]) -> [Highlight] {
        guard !highlights.isEmpty else { return notes.map { Highlight(title: $0) } }
        return Array(highlights.prefix(4))
    }
}
