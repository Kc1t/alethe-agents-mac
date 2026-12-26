@testable import AletheTerminal
import Foundation
import Testing

@Suite struct ScrollbackReplayTests {
    private static let fileSize = 3 << 20

    @Test func aLongColouredHistoryReplaysOnlyACleanBoundedTail() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "pane.bin")
        var history = Data()
        var line = 0
        while history.count < Self.fileSize {
            history.append(Data("\u{1b}[38;2;\(line % 255);100;200mcoloured line \(line)\u{1b}[0m\r\n".utf8))
            line += 1
        }
        try history.write(to: url)
        let replay = ScrollbackFile(url: url).load()
        #expect(replay.count <= ScrollbackFile.replayLimit)
        #expect(replay.count > ScrollbackFile.replayLimit / 2)
        #expect(ScrollbackFile.safeTail(history, capacity: replay.count) == replay)
        #expect(history.suffix(replay.count) == replay)
    }

    @Test func aCutInsideTextStartsAtTheNextLineOrSequence() {
        #expect(ScrollbackFile.cleanStart(Data("ed text\r\nnext".utf8)) == Data("next".utf8))
        #expect(ScrollbackFile.cleanStart(Data("8;2;1m\u{1b}[0mok".utf8)) == Data("\u{1b}[0mok".utf8))
        #expect(ScrollbackFile.cleanStart(Data("\u{1b}[0mok".utf8)) == Data("\u{1b}[0mok".utf8))
        #expect(ScrollbackFile.cleanStart(Data("plain".utf8)).isEmpty)
    }

    @Test func aCutInsideATitleOrClipboardPayloadNeverShowsIt() {
        #expect(ScrollbackFile.cleanStart(Data("ret title\u{7}after".utf8)) == Data("after".utf8))
        #expect(ScrollbackFile.cleanStart(Data("c2VjcmV0\nc2VjcmV0\u{1b}\\after".utf8)) == Data("after".utf8))
        #expect(ScrollbackFile.cleanStart(Data("c2VjcmV0c2VjcmV0".utf8)).isEmpty)
    }
}
