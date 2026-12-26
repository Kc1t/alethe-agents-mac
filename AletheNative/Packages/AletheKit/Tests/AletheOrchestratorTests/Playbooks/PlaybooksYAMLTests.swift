import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private let tricky = [
    "1d", "4o", "2b", "0x10", "12:30", "1_000", "1e5", ".5", "+1", "-1", "true", "False", "null", "yes", "no", "on",
    "Off", "y", "N", "~", "", " padded ", "a: b", "a #b", "key:", "@x", "`x", "*x", "&x", "!x", "%x", "|x", ">x",
    "-x", "?x", ",x", "[x]", "{x}", "#x", "it's", "say \"hi\"", "back\\slash", "tab\there", "line\nbreak",
    "nel\u{85}", "ls\u{2028}", "ps\u{2029}", "2026-11-07", ".inf", "-.nan", "claude-opus-above:50",
    "not kind:research", "gpt-5.1",
]

private func reason(_ text: String) -> String {
    do throws(PlaybooksYAMLError) {
        _ = try PlaybooksYAML.parse(text)
        return ""
    } catch {
        return error.description
    }
}

@Suite struct PlaybooksYAMLTests {
    @Test func readsTheBundledPlaybooks() throws {
        let data = try #require(try PlaybooksYAML.parse(PlaybooksFile.bundled).objectValue)
        #expect(data["playbooks"]?.objectValue?.keys.contains("complete") == true)
        #expect(data["providers"] == ["claude", "codex"])
        let tiers = data["tiers"]?.objectValue?["cheap"]?.objectValue?["claude"]
        #expect(tiers == ["model": "haiku", "effort": "low"])
        #expect(data["quota"]?.objectValue?["criticalThreshold"] == 80)
    }

    @Test func namesTheLineOfAnError() {
        #expect(reason("a: 1\n\tb: 2") == "line 2: tabs are not supported for indentation")
        #expect(reason("a: 1\na: 2") == "line 2: duplicate mapping key 'a'")
        #expect(reason("a: yes").contains("quote this scalar"))
        #expect(reason("a:\n") == "line 1: a needs a value; use {} or [] for an empty collection")
        #expect(reason("") == "line 1: playbooks must not be empty")
        #expect(reason("a: [1, 2") == "line 1: expected ',' or ']'")
        #expect(reason("a: 0x10") == "line 1: unsupported numeric syntax; use a decimal number or quote it")
    }

    @Test func readsBlockListsOfMappingsFlowCollectionsAndComments() throws {
        let text = """
            # a comment
            phases:
              - id: read   # trailing
                readOnly: true
                workers: 2
                if: [kind:research, "not risky"]
              - { id: build, tier: 'it''s' }
            quota: { criticalThreshold: 80.5, planEnds: {} }
            names: ["a\\tb", "\\u00e9"]
            """
        let parsed = try PlaybooksYAML.parse(text)
        let expected: OrderedJSON = [
            "phases": [
                ["id": "read", "readOnly": true, "workers": 2, "if": ["kind:research", "not risky"]],
                ["id": "build", "tier": "it's"],
            ],
            "quota": ["criticalThreshold": .number("80.5"), "planEnds": [:]],
            "names": ["a\tb", "é"],
        ]
        #expect(parsed == expected)
    }

    @Test func writesWhatItReadsBackUnchanged() throws {
        let data = try PlaybooksYAML.parse(PlaybooksFile.bundled)
        let once = PlaybooksYAML.emit(data)
        #expect(try PlaybooksYAML.parse(once) == data)
        #expect(PlaybooksYAML.emit(try PlaybooksYAML.parse(once)) == once)
        #expect(once.hasPrefix(PlaybooksYAML.header.joined(separator: "\n") + "\n"))
    }

    @Test func quotesEveryScalarTheParsersWouldMisread() throws {
        let block = OrderedJSON.array(tricky.map { ["value": .string($0), "other": .string($0)] })
        let named = tricky.enumerated().filter { !$0.element.isEmpty }
        let map = OrderedJSONObject(named.map { ($0.element, OrderedJSON.integer($0.offset)) })
        let deep = OrderedJSONObject(tricky.enumerated().map { ("k\($0.offset)", OrderedJSON.string($0.element)) })
        let root: OrderedJSON = [
            "list": .array(tricky.map(OrderedJSON.string)), "block": block, "map": .object(map),
            "nested": ["deep": .object(deep)],
        ]
        #expect(try PlaybooksYAML.parse(PlaybooksYAML.emit(root)) == root)
    }

    @Test func writesAListInsideAListAsAFlowListItsOwnReaderAccepts() throws {
        let long = OrderedJSON.array((1...20).map { OrderedJSON.string("condition-\($0)") })
        let mixed: OrderedJSON = [["x": 1, "y": [long]], [], ["a", "b"]]
        let phase: OrderedJSON = ["id": "build", "if": [long, ["kind:code"]]]
        let root: OrderedJSON = ["rules": [long, mixed, "plain"], "phases": [phase]]
        let text = PlaybooksYAML.emit(root)
        #expect(try PlaybooksYAML.parse(text) == root, "\(text)")
        #expect(PlaybooksYAML.emit(try PlaybooksYAML.parse(text)) == text)
    }

    @Test func leavesPlainWordsAndConditionTokensUnquoted() {
        let text = PlaybooksYAML.emit(["a": ["kind:research", "gpt-5.1-codex", "claude/opus"]])
        #expect(text.contains("a: [kind:research, gpt-5.1-codex, claude/opus]"))
    }

    @Test func theParsedBundleIsADocumentTheCoreCanUse() throws {
        let loaded = PlaybooksLoaded(document: try PlaybooksYAML.parse(PlaybooksFile.bundled), nowMs: 1)
        #expect(loaded.error == nil, "\(loaded.error ?? "")")
        let catalog = try loaded.usable()
        #expect(catalog.playbooks.map(\.id).contains("scout-then-build"))
        #expect(catalog.pickOrder.count == 11)
    }
}
