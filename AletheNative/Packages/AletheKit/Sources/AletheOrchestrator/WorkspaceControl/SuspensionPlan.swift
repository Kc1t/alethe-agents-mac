public enum SuspensionPlan {
    public static let spawnGraceSeconds = 120
    public static let defaultIdleMinutes = 10

    public enum Refusal: String, Sendable {
        case caller = "it is your own terminal"
        case shell = "it is a shell, and closing it would lose what runs in it"
        case notRunning = "it is not running"
        case working = "it is working"
        case needsInput = "it is waiting for an answer from the person"
        case onScreen = "it is on screen"
        case justStarted = "it started less than two minutes ago"
        case pendingMessage = "it has not started on its first message, so it may be asking the person something"
        case workers = "workers it delegated have not finished"
        case backgroundCommand = "a command it started is still running"
        case recent = "it was active more recently than the idle time asked for"
        case notResumable = "its conversation could not be resumed later"
    }

    public static func refusal(
        for terminal: ControlledTerminal,
        caller: String,
        idleSeconds: Int
    ) -> Refusal? {
        let rules: [(applies: Bool, refusal: Refusal)] = [
            (terminal.id == caller, .caller),
            (terminal.isShell, .shell),
            (!terminal.isRunning, .notRunning),
            (terminal.isBusy, .working),
            (terminal.needsAnswer, .needsInput),
            (terminal.isVisible || terminal.isInUse, .onScreen),
            ((terminal.ageSeconds ?? 0) < spawnGraceSeconds, .justStarted),
            (terminal.hasPendingMessage, .pendingMessage),
            (terminal.liveWorkers > 0, .workers),
            (terminal.runsBackgroundCommand, .backgroundCommand),
            ((terminal.quietSeconds ?? 0) < idleSeconds, .recent),
        ]
        return rules.first(where: \.applies)?.refusal
    }

    public static func oldestFirst(_ terminals: [ControlledTerminal]) -> [ControlledTerminal] {
        terminals.sorted { ($0.quietSeconds ?? 0, $1.id) > ($1.quietSeconds ?? 0, $0.id) }
    }
}
