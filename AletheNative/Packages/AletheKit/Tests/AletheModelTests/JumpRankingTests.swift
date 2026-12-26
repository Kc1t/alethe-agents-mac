import AletheModel
import Testing

@Suite struct JumpRankingTests {
    private func entry(_ kind: JumpKind, _ name: String, context: String? = nil, extra: String? = nil,
                       recency: Double = 0) -> JumpCandidate {
        JumpCandidate(kind: kind, key: "\(kind):\(name)", name: name, context: context, extra: extra, recency: recency)
    }

    private func names(_ list: [JumpCandidate]) -> [String] { list.map(\.key) }

    @Test func ignoresCaseAndAccents() {
        #expect(JumpRanking.normalize("Ação Rápida") == "acao rapida")
        #expect(JumpRanking.words("  Café   API ") == ["cafe", "api"])
    }

    @Test func needsEveryWordInTheNameTheProjectOrTheExtraText() {
        let terminal = entry(.terminal, "api server", context: "Alethe", extra: "/repo")
        #expect(JumpRanking.match(terminal, words: JumpRanking.words("alethe server")) == 3)
        #expect(JumpRanking.match(terminal, words: JumpRanking.words("server api")) == 2)
        #expect(JumpRanking.match(terminal, words: JumpRanking.words("repo api")) == 3)
        #expect(JumpRanking.match(terminal, words: JumpRanking.words("alethe web")) == nil)
    }

    @Test func tellsAnExactNameFromAPrefix() {
        #expect(JumpRanking.match(entry(.chat, "Build"), words: JumpRanking.words("build")) == 0)
        #expect(JumpRanking.match(entry(.chat, "Build fix"), words: JumpRanking.words("BUILD")) == 1)
    }

    @Test func listsTerminalsByRecentUseThenProjectsChatsAndCommands() {
        let ranked = JumpRanking.rank([
            entry(.command, "Open settings"),
            entry(.chat, "Fix tests", recency: 5),
            entry(.project, "Alethe"),
            entry(.terminal, "old", recency: 1),
            entry(.terminal, "new", recency: 9),
        ], query: "")
        #expect(names(ranked) == ["terminal:new", "terminal:old", "project:Alethe", "chat:Fix tests",
                                  "command:Open settings"])
    }

    @Test func putsExactAndPrefixNamesAheadOfWordMatchesOfAnyKind() {
        let ranked = JumpRanking.rank([
            entry(.terminal, "claude", context: "deploy", recency: 9),
            entry(.command, "Deploy preview"),
            entry(.project, "deploy"),
        ], query: "deploy")
        #expect(names(ranked) == ["project:deploy", "command:Deploy preview", "terminal:claude"])
    }

    @Test func capsTheList() {
        let many = (0..<5).map { entry(.terminal, "t\($0)") }
        #expect(JumpRanking.rank(many, query: "", limit: 3).count == 3)
    }
}
