@testable import AletheAgents
import Foundation
import Testing

struct TranscriptTallyTests {
    private func path() -> String {
        FileManager.default.temporaryDirectory.appending(path: "tally-\(UUID().uuidString).jsonl").path
    }

    private func append(_ text: String, to path: String) throws {
        guard let handle = FileHandle(forWritingAtPath: path) else {
            try Data(text.utf8).write(to: URL(filePath: path))
            return
        }
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }

    private func lines(_ tally: TranscriptTally<[String]>, _ path: String) -> [String] {
        tally.state(atPath: path) { seen, line in
            seen.append(String(bytes: line, encoding: .utf8) ?? "")
            return true
        }
    }

    @Test func theSecondPassReadsOnlyWhatWasAppended() throws {
        let file = path()
        defer { try? FileManager.default.removeItem(atPath: file) }
        let tally = TranscriptTally(initial: [String]())
        try append("one\ntwo\n", to: file)
        #expect(lines(tally, file) == ["one", "two"])
        #expect(tally.bytesRead == 8)
        try append("three\n", to: file)
        #expect(lines(tally, file) == ["one", "two", "three"])
        #expect(tally.bytesRead == 14)
        #expect(lines(tally, file) == ["one", "two", "three"])
        #expect(tally.bytesRead == 14)
    }

    @Test func aTruncatedFileIsReadAgainFromTheStart() throws {
        let file = path()
        defer { try? FileManager.default.removeItem(atPath: file) }
        let tally = TranscriptTally(initial: [String]())
        try append("one\ntwo\nthree\n", to: file)
        #expect(lines(tally, file).count == 3)
        let handle = try #require(FileHandle(forWritingAtPath: file))
        try handle.truncate(atOffset: 4)
        try handle.close()
        #expect(lines(tally, file) == ["one"])
        #expect(tally.bytesRead == 18)
    }

    @Test func aReplacedFileIsReadAgainFromTheStart() throws {
        let file = path()
        defer { try? FileManager.default.removeItem(atPath: file) }
        let tally = TranscriptTally(initial: [String]())
        try append("old\n", to: file)
        #expect(lines(tally, file) == ["old"])
        try Data("new\nlonger\n".utf8).write(to: URL(filePath: file), options: .atomic)
        #expect(lines(tally, file) == ["new", "longer"])
    }

    @Test func anUnfinishedLastLineCountsButIsReadAgainWhenComplete() throws {
        let file = path()
        defer { try? FileManager.default.removeItem(atPath: file) }
        let tally = TranscriptTally(initial: [String]())
        try append("one\ntw", to: file)
        #expect(lines(tally, file) == ["one", "tw"])
        try append("o\n", to: file)
        #expect(lines(tally, file) == ["one", "two"])
    }

    @Test func aLineLongerThanAReadChunkIsResumedAfterIt() throws {
        let file = path()
        defer { try? FileManager.default.removeItem(atPath: file) }
        let tally = TranscriptTally(initial: [String]())
        let long = String(repeating: "x", count: 300 * 1024)
        try append("one\n\(long)\n", to: file)
        #expect(lines(tally, file).map(\.count) == [3, long.count])
        try append("two\n", to: file)
        #expect(lines(tally, file).map(\.count) == [3, long.count, 3])
        #expect(tally.bytesRead == UInt64(4 + long.count + 1 + 4))
    }

    @Test func costsKeepTheirTotalsAcrossAppends() throws {
        let file = path()
        defer { try? FileManager.default.removeItem(atPath: file) }
        let usage = #"{"type":"assistant","message":{"model":"claude-opus-4","#
            + #""usage":{"input_tokens":10,"output_tokens":5}}}"#
        try append(usage + "\n", to: file)
        #expect(SessionCosts.claude(transcript: file).input == 10)
        try append(usage + "\n", to: file)
        #expect(SessionCosts.claude(transcript: file).input == 20)
        #expect(SessionCosts.claude(transcript: file).output == 10)
    }
}
