@testable import AletheAgents
import Foundation
import Testing

@Suite struct TranscriptImagesTests {
    private func home() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "alethe-transcript-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home.appending(path: ".claude/projects/-tmp-app"),
                                                withIntermediateDirectories: true)
        return home
    }

    private func image(_ text: String) -> String {
        #"{"type":"image","source":{"type":"base64","media_type":"image/png","data":"\#(Data(text.utf8).base64EncodedString())"}}"#
    }

    private func images(in file: URL, atMost count: Int = .max, searching limit: Int = .max / 2) -> [String] {
        var seen: [String] = []
        TranscriptImages.newestFirst(in: file, searching: limit) { data in
            seen.append(String(bytes: data, encoding: .utf8) ?? "")
            return seen.count < count
        }
        return seen
    }

    @Test func readsImagesFromTheNewestToTheOldest() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        let lines = [
            #"{"type":"user","message":{"content":[\#(image("first")),\#(image("second"))]}}"#,
            #"{"type":"assistant","message":{"content":"no picture here"}}"#,
            #"{"message":{"content":[{"type":"tool_result","content":[\#(image("third"))]}]},"toolUseResult":{"type":"image/png"}}"#,
            #"{"broken":"#,
        ]
        let file = home.appending(path: ".claude/projects/-tmp-app/abc.jsonl")
        try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        let found = try #require(TranscriptImages.transcript(sessionID: "abc", homeDirectory: home.path))
        #expect(images(in: found) == ["third", "second", "first"])
        #expect(images(in: found, atMost: 1) == ["third"])
        #expect(!images(in: found, searching: 60).contains("first"))
    }

    @Test func unknownSessionsHaveNoTranscript() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(TranscriptImages.transcript(sessionID: "abc", homeDirectory: home.path) == nil)
        #expect(TranscriptImages.transcript(sessionID: "../abc", homeDirectory: home.path) == nil)
        #expect(TranscriptImages.transcript(sessionID: "", homeDirectory: home.path) == nil)
    }
}
