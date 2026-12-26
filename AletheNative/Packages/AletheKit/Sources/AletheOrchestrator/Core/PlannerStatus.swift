import AletheIntegrations
import Foundation

enum PlannerStatus {
    static let specCharacters = 240
    static let summaryCharacters = 400
    static let planSteps = 3
    static let settledShown = 10
    static let settledShownWithAll = 40
    static let plannersShownWithAll = 20
    static let shellsShownWithAll = 20

    static func make(_ snapshot: OrchestratorSnapshot, planner: String?, all: Bool) -> OrderedJSON {
        guard case .object(var object) = snapshot.json else { return snapshot.json }
        let listed = snapshot.jobs.filter { all || planner == nil || $0.plannerID == planner }
        let kept = recent(listed, keepingSettled: all ? settledShownWithAll : settledShown).map(trimmed)
        object["jobs"] = .array(kept.map(\.json))
        object["omitted"] = .integer(snapshot.jobs.count - kept.count)
        guard let planner else { return .object(object) }
        let planners = shown(snapshot.planners, caller: planner, all: all)
        object["planners"] = .array(planners.map(\.json))
        object["omittedPlanners"] = .integer(snapshot.planners.count - planners.count)
        let shells = shown(snapshot.shells, caller: planner, all: all)
        object["shells"] = .array(shells.map(\.json))
        object["omittedShells"] = .integer(snapshot.shells.count - shells.count)
        return .object(object)
    }

    static func shown(_ shells: [Shell], caller: String, all: Bool) -> [Shell] {
        let owned = { (shell: Shell) in shell.owner?.id == caller }
        guard all else { return shells.filter(owned) }
        let newest = Array(shells.reversed())
        let ranked: [Shell] = [true, false].flatMap { mine in
            [true, false].flatMap { running in
                newest.filter { owned($0) == mine && ($0.status == .running) == running }
            }
        }
        return Array(ranked.prefix(shellsShownWithAll))
    }

    static func recent(_ jobs: [JobSnapshot], keepingSettled limit: Int) -> [JobSnapshot] {
        var older = max(jobs.filter(\.status.settled).count - limit, 0)
        var kept: [JobSnapshot] = []
        for job in jobs {
            if job.status.settled, older > 0 {
                older -= 1
            } else {
                kept.append(job)
            }
        }
        return kept
    }

    static func trimmed(_ job: JobSnapshot) -> JobSnapshot {
        var job = job
        job.spec = head(job.spec, limit: specCharacters)
        job.summary = orchestratorTail(job.summary, limit: summaryCharacters)
        job.plan = Array(job.plan.suffix(planSteps))
        if let total = job.tokens?.objectValue?["total"] { job.tokens = ["total": total] }
        return job
    }

    static func shown(_ planners: [Planner], caller: String, all: Bool) -> [Planner] {
        let mine = planners.filter { $0.id == caller }
        guard all else { return mine }
        let others = planners.filter { $0.id != caller }.reversed()
        return Array((mine + others).prefix(plannersShownWithAll))
    }

    static func head(_ text: String, limit: Int) -> String {
        let scalars = text.unicodeScalars
        guard scalars.count > limit else { return text }
        var cut = String.UnicodeScalarView()
        cut.append(contentsOf: scalars.prefix(limit))
        return String(cut) + "…"
    }
}
