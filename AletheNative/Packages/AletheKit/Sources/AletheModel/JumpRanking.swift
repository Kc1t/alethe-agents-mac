import Foundation

public enum JumpKind: Int, Comparable, Sendable {
    case terminal
    case project
    case chat
    case command

    public static func < (lhs: JumpKind, rhs: JumpKind) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct JumpCandidate: Equatable, Sendable {
    public var kind: JumpKind
    public var key: String
    public var name: String
    public var context: String?
    public var extra: String?
    public var recency: Double

    public init(kind: JumpKind, key: String, name: String, context: String? = nil, extra: String? = nil,
                recency: Double = 0) {
        self.kind = kind
        self.key = key
        self.name = name
        self.context = context
        self.extra = extra
        self.recency = recency
    }
}

public enum JumpRanking {
    public static let maximumResults = 100

    public static func normalize(_ text: String) -> String {
        text.folding(options: .diacriticInsensitive, locale: nil).lowercased()
    }

    public static func words(_ query: String) -> [String] {
        normalize(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    public static func match(_ candidate: JumpCandidate, words: [String]) -> Int? {
        guard !words.isEmpty else { return 3 }
        let name = normalize(candidate.name)
        let phrase = words.joined(separator: " ")
        if name == phrase { return 0 }
        if name.hasPrefix(phrase) { return 1 }
        if words.allSatisfy({ name.contains($0) }) { return 2 }
        let rest = normalize("\(candidate.context ?? "") \(candidate.extra ?? "")")
        return words.allSatisfy { name.contains($0) || rest.contains($0) } ? 3 : nil
    }

    public static func rank(_ candidates: [JumpCandidate], query: String,
                            limit: Int = maximumResults) -> [JumpCandidate] {
        let needle = words(query)
        let scored = candidates.enumerated().compactMap { index, candidate in
            match(candidate, words: needle).map { ScoredJump(candidate: candidate, match: $0, index: index) }
        }
        return scored.sorted(by: ScoredJump.ranksBefore).prefix(limit).map(\.candidate)
    }
}

private struct ScoredJump {
    let candidate: JumpCandidate
    let match: Int
    let index: Int

    private var band: Int { min(match, 2) }

    static func ranksBefore(_ lhs: ScoredJump, _ rhs: ScoredJump) -> Bool {
        if lhs.band != rhs.band { return lhs.band < rhs.band }
        if lhs.candidate.kind != rhs.candidate.kind { return lhs.candidate.kind < rhs.candidate.kind }
        if lhs.match != rhs.match { return lhs.match < rhs.match }
        if lhs.candidate.recency != rhs.candidate.recency { return lhs.candidate.recency > rhs.candidate.recency }
        return lhs.index < rhs.index
    }
}
