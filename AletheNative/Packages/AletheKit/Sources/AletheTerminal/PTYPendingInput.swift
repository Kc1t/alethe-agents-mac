import Foundation

struct PTYPendingInput {
    enum Attempt: Equatable {
        case wrote(Int)
        case wouldBlock
        case failed
    }

    enum Outcome: Equatable {
        case drained
        case blocked
        case failed
    }

    private var chunks: [Data] = []
    private(set) var byteCount = 0

    var isEmpty: Bool { chunks.isEmpty }

    mutating func append(_ data: Data) {
        guard !data.isEmpty else { return }
        chunks.append(data)
        byteCount += data.count
    }

    mutating func flush(_ attempt: (UnsafeRawBufferPointer) -> Attempt) -> Outcome {
        while let head = chunks.first {
            let result = head.withUnsafeBytes(attempt)
            guard case .wrote(let count) = result, count > 0 else {
                return result == .failed ? .failed : .blocked
            }
            consume(min(count, head.count))
        }
        return .drained
    }

    mutating func removeAll() {
        chunks = []
        byteCount = 0
    }

    private mutating func consume(_ count: Int) {
        byteCount -= count
        let rest = chunks[0].dropFirst(count)
        guard rest.isEmpty else {
            chunks[0] = rest
            return
        }
        chunks.removeFirst()
    }
}
