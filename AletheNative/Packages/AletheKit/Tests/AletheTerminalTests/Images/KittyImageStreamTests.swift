@testable import AletheTerminal
import Foundation
import Testing

@Suite struct KittyImageStreamTests {
    private func send(_ id: Int, _ parts: [String], format: Int = 100) -> String {
        parts.enumerated().map { index, part in
            let more = index < parts.count - 1 ? 1 : 0
            return index == 0 ? "\u{1b}_Ga=T,U=1,q=2,f=\(format),i=\(id),c=2,r=1,p=1,m=\(more);\(part)\u{1b}\\"
                : "\u{1b}_Gm=\(more),q=2;\(part)\u{1b}\\"
        }.joined()
    }

    private func split(_ text: String) -> [String] {
        let encoded = Data(text.utf8).base64EncodedString()
        let middle = encoded.index(encoded.startIndex, offsetBy: 4)
        return [String(encoded[..<middle]), String(encoded[middle...])]
    }

    @Test func joinsThePartsOfTheRightImage() {
        let stream = Data(("text" + send(7, split("first image")) + "\u{1b}[2J" + send(8, split("second image"))).utf8)
        #expect(KittyImageStream.png(7, in: stream) == Data("first image".utf8))
        #expect(KittyImageStream.png(8, in: stream) == Data("second image".utf8))
        #expect(KittyImageStream.png(9, in: stream) == nil)
    }

    @Test func theLastOneSentWins() {
        let erased = send(7, split("old picture")) + "\u{1b}_Ga=d,d=I,i=7,q=2\u{1b}\\"
        let stream = erased + send(7, split("new picture"))
        #expect(KittyImageStream.png(7, in: Data(stream.utf8)) == Data("new picture".utf8))
    }

    @Test func anUnfinishedOrRawImageIsIgnored() {
        let whole = send(7, split("whole picture"))
        let half = String(send(7, split("half a picture")).prefix(70))
        #expect(KittyImageStream.png(7, in: Data((whole + half).utf8)) == Data("whole picture".utf8))
        #expect(KittyImageStream.png(7, in: Data(send(7, split("raw pixels"), format: 32).utf8)) == nil)
    }
}
