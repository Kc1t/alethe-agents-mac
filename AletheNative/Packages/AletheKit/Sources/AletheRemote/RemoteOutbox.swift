import Foundation

enum RemoteOutbox {
    static let capacity = 256

    static func make() -> (stream: AsyncStream<String>, continuation: AsyncStream<String>.Continuation) {
        AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingOldest(capacity))
    }

    static func deliver(_ message: String, to outbox: AsyncStream<String>.Continuation) -> Bool {
        if case .enqueued = outbox.yield(message) { return true }
        outbox.finish()
        return false
    }
}
