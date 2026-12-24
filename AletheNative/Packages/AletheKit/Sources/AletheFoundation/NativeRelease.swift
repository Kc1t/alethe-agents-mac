import Foundation

public struct NativeVersion: Comparable, Hashable, Sendable {
    private static let prefixes = ["mac-native-v", "v"]
    private let parts: [Int]

    public init?(_ tag: String) {
        let prefix = Self.prefixes.first(where: tag.hasPrefix) ?? ""
        let fields = tag.dropFirst(prefix.count).split(separator: ".", omittingEmptySubsequences: false)
        let parts = fields.compactMap { $0.allSatisfy(\.isNumber) ? Int($0) : nil }
        guard fields.count == 3, parts.count == 3 else { return nil }
        self.parts = parts
    }

    public var text: String { parts.map(String.init).joined(separator: ".") }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.parts.lexicographicallyPrecedes(rhs.parts) }
}

public struct NativeRelease: Hashable, Sendable {
    public let tag: String
    public let version: NativeVersion
    public let page: URL
    public let installer: URL
    public let notes: String
    public let published: Date?
}
