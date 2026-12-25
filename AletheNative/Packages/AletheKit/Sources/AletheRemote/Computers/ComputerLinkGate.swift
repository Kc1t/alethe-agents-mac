import Synchronization

public final class ComputerLinkGate: Sendable {
    public static let disabledHere = "linked computers are turned off here: "
        + "the person can turn on the Computers plugin"
    private let state: Mutex<Bool>

    public init() { state = Mutex(false) }
    public var isEnabled: Bool { state.withLock { $0 } }
    func whileEnabled(_ body: () throws(ComputerLinkError) -> Void) throws(ComputerLinkError) {
        let result: Result<Void, ComputerLinkError> = state.withLock { enabled in
            guard enabled else { return .failure(ComputerLinkError(.refused, Self.disabledHere)) }
            do throws(ComputerLinkError) {
                try body()
                return .success(())
            } catch { return .failure(error) }
        }
        try result.get()
    }

    func enable() { state.withLock { $0 = true } }
    func disable() { state.withLock { $0 = false } }
}
