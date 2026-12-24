public struct LinkedRemoteControlPolicy: Sendable {
    public enum Action { case enable, disable }
    public struct State {
        public var pluginEnabled = false
        public var allowsControl = false
        public var hasLinks = false
        public var remoteEnabled = false
        public var connectedPhones: Int?

        public init() {}
    }

    private var startedForLinks = false

    public init() {}

    public mutating func claimManually() { startedForLinks = false }

    public mutating func reconcile(_ state: State) -> Action? {
        if state.pluginEnabled {
            guard state.allowsControl, state.hasLinks, !state.remoteEnabled else { return nil }
            startedForLinks = true
            return .enable
        }
        guard startedForLinks else { return nil }
        startedForLinks = false
        return state.connectedPhones == 0 ? .disable : nil
    }
}
