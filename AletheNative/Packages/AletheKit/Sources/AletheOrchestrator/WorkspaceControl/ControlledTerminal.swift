import AletheIntegrations

public struct ControlledTerminal: Hashable, Sendable, Identifiable {
    public enum State: String, Sendable {
        case running, suspended, stopped, exited, failed

        public static func shown(_ known: State?, isPreparing: Bool, isHibernated: Bool) -> State {
            guard !isPreparing else { return .running }
            return known ?? (isHibernated ? .suspended : .stopped)
        }
    }

    public enum Activity: String, Sendable {
        case starting, idle, working, done
        case needsInput = "needs_input"
    }

    static let quietAfterTurnSeconds = 5

    public var id: String
    public var title: String
    public var agent: String
    public var state: State
    public var activity: Activity?
    public var quietSeconds: Int?
    public var ageSeconds: Int?
    public var memoryMB: Int?
    public var liveWorkers = 0
    public var isShell = false
    public var isVisible = false
    public var isInUse = false
    public var isBeingTyped = false
    public var runsBackgroundCommand = false
    public var hasPendingMessage = false
    public var gridID: String?
    public var report: AgentReport?

    public init(id: String, title: String, agent: String, state: State) {
        self.id = id
        self.title = title
        self.agent = agent
        self.state = state
    }

    public var isRunning: Bool { state == .running }
    var isPrinting: Bool { isRunning && quietSeconds.map { $0 < Self.quietAfterTurnSeconds } == true }
    public var isBusy: Bool { isRunning && (activity == .working || activity == .starting) }
    public var needsAnswer: Bool { isRunning && activity == .needsInput }
    var isHeldAtStart: Bool { isRunning && !isBusy && hasPendingMessage }

    func json(caller: String) -> OrderedJSON {
        var object: OrderedJSONObject = [
            "terminalId": .string(id),
            "title": .string(title),
            "agent": .string(agent),
            "state": .string(state.rawValue),
        ]
        object["activity"] = isRunning ? activity.map { .string($0.rawValue) } : nil
        object["quietSeconds"] = isRunning ? quietSeconds.map { .integer($0) } : nil
        object["memoryMB"] = isRunning ? memoryMB.map { .integer($0) } : nil
        object["onScreen"] = isVisible ? true : nil
        object["liveWorkers"] = liveWorkers > 0 ? .integer(liveWorkers) : nil
        object["firstMessagePending"] = hasPendingMessage ? true : nil
        object["backgroundCommand"] = runsBackgroundCommand ? true : nil
        object["report"] = report?.json
        object["gridId"] = gridID.map { .string($0) }
        object["you"] = id == caller ? true : nil
        return .object(object)
    }
}
