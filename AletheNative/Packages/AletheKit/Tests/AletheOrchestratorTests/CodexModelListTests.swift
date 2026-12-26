import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private let windowsResult = #"""
{"data":[{"id":"gpt-6.1-sol","model":"gpt-6.1-sol","displayName":"GPT-6.1 Sol","defaultReasoningEffort":"low",
"supportedReasoningEfforts":[{"reasoningEffort":"low","description":"fast"},
{"reasoningEffort":"high","description":"deep"}],"hidden":false},
{"id":"internal","model":"internal","displayName":"Internal","defaultReasoningEffort":"medium",
"supportedReasoningEfforts":[],"hidden":true}],"nextCursor":null}
"""#

private let windowsReplyLine = #"{"id":2,"result":{"data":[{"id":"m1","model":"m1","displayName":"M1","#
    + #""defaultReasoningEffort":"low","supportedReasoningEfforts":[{"reasoningEffort":"low"}],"hidden":false}],"#
    + #""nextCursor":null}}"#

private actor AskCount {
    private(set) var value = 0
    func next() -> Int { value += 1; return value }
}

private func fakeCodex(_ answer: String, tag: String) throws -> Launcher {
    let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-models-\(tag)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let script = folder.appending(path: "codex.sh")
    try """
    while IFS= read -r line; do
      case "$line" in
        *'"method":"initialize"'*) printf '{"id":1,"result":{}}\\n' ;;
        *'"method":"model/list"'*) \(answer) ;;
      esac
    done
    """.write(to: script, atomically: true, encoding: .utf8)
    return Launcher(kind: WorkerAgent.codex, program: URL(filePath: "/bin/sh"), arguments: [script.path])
}

private func ask(_ launcher: Launcher, timeout: Duration = .seconds(10)) async throws(CodexModelListError)
    -> [CodexModelOption] {
    try await CodexModelList.ask(launcher, environment: ProcessInfo.processInfo.environment,
                                 directory: FileManager.default.temporaryDirectory, timeout: timeout)
}

@Suite struct CodexModelListTests {
    @Test func theListKeepsVisibleModelsAndTheirEfforts() throws {
        let options = CodexModelList.options(from: try OrderedJSON.parse(windowsResult))
        #expect(options == [CodexModelOption(model: "gpt-6.1-sol", name: "GPT-6.1 Sol", defaultEffort: "low",
                                             efforts: ["low", "high"])])
    }

    @Test func aModelWithoutADisplayNameShowsItsIDAndOneWithoutAModelIsLeftOut() throws {
        let result = try OrderedJSON.parse(#"{"data":[{"model":"plain"},{"displayName":"No model"}]}"#)
        #expect(CodexModelList.options(from: result) == [
            CodexModelOption(model: "plain", name: "plain", defaultEffort: nil, efforts: []),
        ])
        #expect(CodexModelList.options(from: nil).isEmpty)
    }

    @Test func theRequestsAskForOnePageOfAHundred() {
        let rendered = CodexModelList.requests.map { $0.compactRendered() }
        #expect(rendered.count == 3)
        #expect(rendered[0].contains(#""method":"initialize""#))
        #expect(rendered[1] == #"{"method":"initialized"}"#)
        #expect(rendered[2] == #"{"id":2,"method":"model/list","params":{"limit":100}}"#)
    }

    @Test func effortsFollowTheChosenModel() {
        let models = [
            CodexModelOption(model: "a", name: "A", defaultEffort: "low", efforts: ["low", "high"]),
            CodexModelOption(model: "b", name: "B", defaultEffort: nil, efforts: ["minimal", "high"]),
        ]
        #expect(CodexModelList.efforts(for: "b", in: models) == ["minimal", "high"])
        #expect(CodexModelList.efforts(for: nil, in: models) == ["low", "high", "minimal"], "the CLI default")
        #expect(CodexModelList.efforts(for: "unlisted", in: models) == ["low", "high", "minimal"])
        #expect(CodexModelList.efforts(for: "a", in: []) == ["low", "medium", "high", "xhigh", "max"])
    }

    @Test func aRealCodexReplyIsRead() async throws {
        let launcher = try fakeCodex("printf '%s\\n' '\(windowsReplyLine)'", tag: "reply")
        let models = try await ask(launcher)
        #expect(models == [CodexModelOption(model: "m1", name: "M1", defaultEffort: "low", efforts: ["low"])])
    }

    @Test func anErrorReplyIsAFailure() async throws {
        let launcher = try fakeCodex(#"printf '{"id":2,"error":{"code":-32601,"message":"nope"}}\n'"#, tag: "error")
        await #expect(throws: CodexModelListError.self) { try await ask(launcher) }
    }

    @Test func aCodexThatExitsOrStaysSilentIsAFailure() async throws {
        let exits = try fakeCodex("exit 0", tag: "exit")
        await #expect(throws: CodexModelListError.exited) { try await ask(exits) }
        let silent = try fakeCodex(":", tag: "silent")
        await #expect(throws: CodexModelListError.timedOut) { try await ask(silent, timeout: .milliseconds(300)) }
    }

    @Test func theCatalogReusesAListAndForgetsAFailure() async {
        let count = AskCount()
        let catalog = CodexModelCatalog()
        let failed = try? await catalog.models { () async throws(CodexModelListError) -> [CodexModelOption] in
            _ = await count.next()
            throw CodexModelListError.timedOut
        }
        #expect(failed == nil)
        for _ in 0..<2 {
            let models = try? await catalog.models { () async throws(CodexModelListError) -> [CodexModelOption] in
                _ = await count.next()
                return [CodexModelOption(model: "m", name: "M", defaultEffort: nil, efforts: [])]
            }
            #expect(models?.first?.model == "m")
        }
        #expect(await count.value == 2, "one failed ask and one that is reused")
        let expired = CodexModelCatalog(lifetime: .zero)
        for _ in 0..<2 {
            _ = try? await expired.models { () async throws(CodexModelListError) -> [CodexModelOption] in
                _ = await count.next()
                return []
            }
        }
        #expect(await count.value == 4)
    }
}
