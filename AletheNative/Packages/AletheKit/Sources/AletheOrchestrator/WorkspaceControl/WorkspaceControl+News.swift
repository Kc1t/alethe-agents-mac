import AletheIntegrations
import Foundation

extension WorkspaceControl {
    private static let remoteWaitMs = 15_000
    private static let pauseAfterAnswer = Duration.seconds(15)
    private static let pauseAfterFailure = Duration.seconds(30)
    private static let outageLimit = Duration.seconds(600)

    public func refreshNews() async {
        for follow in followed.follows where follow.news == nil && follow.computer == nil { check(follow) }
        let away = followed.follows.filter { $0.news == nil }
        followed.keepOutages(of: Set(away.compactMap(\.computer)))
        for (computer, follows) in Dictionary(grouping: away, by: \.computer) {
            guard let computer, !followed.asking.contains(computer),
                  followed.nextQuestion[computer].map({ $0 <= clock.now }) != false else { continue }
            followed.asking.insert(computer)
            Task { await ask(computer, about: follows) }
        }
    }

    public func wakePlanners() async {
        let waiting = Set(followed.follows.filter { $0.news != nil && !$0.isAnnounced }.map(\.planner))
        for planner in waiting.sorted() {
            guard let current = try? terminal(planner) else {
                followed.forget(planner: planner)
                continue
            }
            guard current.isRunning, !current.isBusy, !current.needsAnswer, !current.isBeingTyped else {
                followed.calmPlanners[planner] = nil
                continue
            }
            let calm = followed.calmPlanners[planner] ?? clock.now
            followed.calmPlanners[planner] = calm
            guard clock.now - calm >= pace.settle, followed.mayWake(planner, at: clock.now) else { continue }
            await wake(planner)
        }
    }

    private func wake(_ planner: String) async {
        let untold = followed.follows(of: planner, among: nil).filter { !$0.isAnnounced }
        let news = untold.compactMap { follow in follow.news.map { (terminal: follow.terminal, news: $0) } }
        guard !news.isEmpty else { return }
        for told in news { followed.update(planner, told.terminal) { $0.isAnnounced = true } }
        followed.countWake(planner, at: clock.now)
        followed.calmPlanners[planner] = nil
        guard await host.wake(planner, with: AgentNotice.text(news)) else {
            for told in news { followed.update(planner, told.terminal) { $0.isAnnounced = false } }
            return
        }
    }

    private func ask(_ computer: String, about asked: [FollowedAgents.Follow]) async {
        defer { followed.asking.remove(computer) }
        guard let computers else { return }
        let arguments: OrderedJSONObject = [
            "terminalIds": .array(Set(asked.map(\.terminal)).sorted().map { .string($0) }),
            "timeoutMs": .integer(Self.remoteWaitMs),
        ]
        do {
            let answer = try await computers.call(computer, tool: Self.waitTool, arguments: arguments)
            followed.failingSince[computer] = nil
            let learned = learn(answer, about: asked)
            followed.nextQuestion[computer] = learned ? nil : clock.now.advanced(by: Self.pauseAfterAnswer)
        } catch {
            let since = followed.failingSince[computer] ?? clock.now
            followed.failingSince[computer] = since
            followed.nextQuestion[computer] = clock.now.advanced(by: Self.pauseAfterFailure)
            if clock.now - since >= Self.outageLimit { giveUp(on: computer, about: asked) }
        }
    }

    private func learn(_ answer: LinkedComputerAnswer, about asked: [FollowedAgents.Follow]) -> Bool {
        let reply = answer.reply.objectValue ?? [:]
        for id in (reply["working"]?.arrayValue ?? []).compactMap({ $0.objectValue?["terminalId"]?.stringValue }) {
            tell(id, among: asked) { $0.isWaitingForPerson = false }
        }
        let items = (reply["news"]?.arrayValue ?? []).compactMap(\.objectValue)
        var isNew = items.isEmpty
        for item in items {
            guard let id = item["terminalId"]?.stringValue,
                  let outcome = item["outcome"]?.stringValue.flatMap(AgentOutcome.init(rawValue:)) else { continue }
            var detail = item
            detail["computer"] = .string(answer.name)
            let project = item["project"]?.stringValue.map { AgentNotice.name($0) + " on " } ?? ""
            let news = AgentNews(outcome: outcome, place: project + AgentNotice.name(answer.name), detail: detail)
            tell(id, among: asked) {
                guard outcome != .needsPerson || !$0.isWaitingForPerson else { return }
                $0.news = news
                isNew = true
            }
        }
        return isNew
    }

    private func giveUp(on computer: String, about asked: [FollowedAgents.Follow]) {
        for follow in asked {
            let detail: OrderedJSONObject = [
                "terminalId": .string(follow.terminal),
                "outcome": .string(AgentOutcome.unreachable.rawValue),
                "computer": .string(computer),
            ]
            let news = AgentNews(outcome: .unreachable, place: AgentNotice.name(computer), detail: detail)
            followed.update(number: follow.number) { $0.news = news }
        }
    }

    private func tell(
        _ id: String, among asked: [FollowedAgents.Follow], _ body: (inout FollowedAgents.Follow) -> Void
    ) {
        for follow in asked where follow.terminal == id { followed.update(number: follow.number, body) }
    }
}
