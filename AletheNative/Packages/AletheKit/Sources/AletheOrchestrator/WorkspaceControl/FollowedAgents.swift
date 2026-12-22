import Observation

@Observable
@MainActor
public final class FollowedAgents {
    typealias Instant = ContinuousClock.Instant

    struct Follow {
        var number = 0
        var planner: String
        var terminal: String
        var computer: String?
        var since: Instant
        var hasWorked = false
        var calmSince: Instant?
        var news: AgentNews?
        var isAnnounced = false
        var isWaitingForPerson = false
    }

    private static let wakesPerHour = 20
    private static let hour = Duration.seconds(3600)

    public internal(set) var links: [AgentLink] = []
    public private(set) var reports: [String: AgentReport] = [:]
    @ObservationIgnored private(set) var follows: [Follow] = []
    @ObservationIgnored var asking: Set<String> = []
    @ObservationIgnored var nextQuestion: [String: Instant] = [:]
    @ObservationIgnored var failingSince: [String: Instant] = [:]
    @ObservationIgnored var calmPlanners: [String: Instant] = [:]
    @ObservationIgnored private var lastNumber = 0
    @ObservationIgnored private var wakes: [String: [Instant]] = [:]

    public init() {}

    var isEmpty: Bool { follows.isEmpty }
    public var isWaiting: Bool { follows.contains { $0.news == nil || !$0.isAnnounced } }

    public func forgetAll() {
        follows = []
        links = []
        calmPlanners = [:]
    }

    func follow(_ follow: Follow) {
        remove(planner: follow.planner, terminal: follow.terminal)
        lastNumber += 1
        var follow = follow
        follow.number = lastNumber
        follows.append(follow)
    }

    func remove(planner: String, terminal: String) {
        follows.removeAll { $0.planner == planner && $0.terminal == terminal }
    }

    func forget(planner: String) {
        follows.removeAll { $0.planner == planner }
        links.removeAll { $0.planner == planner }
        calmPlanners[planner] = nil
        wakes[planner] = nil
    }

    func update(_ planner: String, _ terminal: String, _ body: (inout Follow) -> Void) {
        for index in follows.indices where follows[index].planner == planner && follows[index].terminal == terminal {
            body(&follows[index])
            learn(from: follows[index])
        }
    }

    func update(number: Int, _ body: (inout Follow) -> Void) {
        for index in follows.indices where follows[index].number == number {
            body(&follows[index])
            learn(from: follows[index])
        }
    }

    func keepOutages(of computers: Set<String>) {
        failingSince = failingSince.filter { computers.contains($0.key) }
        nextQuestion = nextQuestion.filter { computers.contains($0.key) }
    }

    func follows(of planner: String, among terminals: [String]?) -> [Follow] {
        follows.filter { $0.planner == planner && terminals?.contains($0.terminal) != false }
    }

    func write(_ report: AgentReport?, for terminal: String) {
        reports[terminal] = report
    }

    func take(_ taken: [Follow]) {
        for follow in taken {
            guard follow.news?.outcome == .needsPerson else {
                remove(planner: follow.planner, terminal: follow.terminal)
                continue
            }
            update(follow.planner, follow.terminal) {
                $0.news = nil
                $0.isAnnounced = false
                $0.isWaitingForPerson = true
            }
        }
    }

    func mayWake(_ planner: String, at now: Instant) -> Bool {
        let recent = (wakes[planner] ?? []).filter { now - $0 < Self.hour }
        wakes[planner] = recent
        return recent.count < Self.wakesPerHour
    }

    func countWake(_ planner: String, at now: Instant) {
        wakes[planner, default: []].append(now)
    }
}
