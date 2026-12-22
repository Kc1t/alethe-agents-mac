import Foundation

@MainActor
public final class RemoteStartRetries {
    static let pauses: [Duration] = [.seconds(5), .seconds(15), .seconds(60), .seconds(300)]

    public private(set) var isTrying = false
    private var pauses = RemoteStartRetries.pauses[...]
    private var next: Task<Void, Never>?
    private let sleep: @Sendable (Duration) async -> Void

    public init(sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }) {
        self.sleep = sleep
    }

    public func schedule(_ start: @escaping @MainActor () -> Void) {
        let pause = pauses.first ?? .zero
        if pauses.count > 1 { pauses.removeFirst() }
        isTrying = true
        next?.cancel()
        next = Task { [sleep] in
            await sleep(pause)
            if !Task.isCancelled { start() }
        }
    }

    public func stop() {
        next?.cancel()
        pauses = Self.pauses[...]
        isTrying = false
    }
}
