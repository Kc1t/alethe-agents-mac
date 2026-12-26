@testable import AletheTerminal
import Foundation
import Testing

@Suite struct PTYPendingInputTests {
    @Test func partialWritesDrainEveryChunkInOrder() {
        var pending = PTYPendingInput()
        pending.append(Data("hello ".utf8))
        pending.append(Data("world".utf8))
        var written = Data()
        let outcome = pending.flush { bytes in
            let step = min(3, bytes.count)
            written.append(contentsOf: bytes.prefix(step))
            return .wrote(step)
        }
        #expect(outcome == .drained)
        #expect(written == Data("hello world".utf8))
        #expect(pending.isEmpty)
        #expect(pending.byteCount == 0)
    }

    @Test func aFullTerminalKeepsTheRestForLater() {
        var pending = PTYPendingInput()
        pending.append(Data("abcdef".utf8))
        var accepted = 4
        var written = Data()
        let attempt: (UnsafeRawBufferPointer) -> PTYPendingInput.Attempt = { bytes in
            guard accepted > 0 else { return .wouldBlock }
            let step = min(accepted, bytes.count)
            accepted -= step
            written.append(contentsOf: bytes.prefix(step))
            return .wrote(step)
        }
        let first = pending.flush(attempt)
        #expect(first == .blocked)
        #expect(pending.byteCount == 2)
        pending.append(Data("gh".utf8))
        accepted = 10
        let second = pending.flush(attempt)
        #expect(second == .drained)
        #expect(written == Data("abcdefgh".utf8))
    }

    @Test func aZeroByteWriteWaitsInsteadOfSpinning() {
        var pending = PTYPendingInput()
        pending.append(Data("x".utf8))
        var attempts = 0
        let outcome = pending.flush { _ in
            attempts += 1
            return .wrote(0)
        }
        #expect(outcome == .blocked)
        #expect(attempts == 1)
        #expect(pending.byteCount == 1)
    }

    @Test func aFailedWriteIsReported() {
        var pending = PTYPendingInput()
        pending.append(Data("x".utf8))
        let outcome = pending.flush { _ in .failed }
        #expect(outcome == .failed)
        pending.removeAll()
        #expect(pending.isEmpty)
    }

    @Test func emptyDataIsIgnored() {
        var pending = PTYPendingInput()
        pending.append(Data())
        let outcome = pending.flush { _ in .failed }
        #expect(pending.isEmpty)
        #expect(outcome == .drained)
    }
}
