import Foundation

@MainActor
enum HomeStatusText {
    static func date(_ milliseconds: Double) -> Date { Date(timeIntervalSince1970: milliseconds / 1000) }

    static func working(_ agent: String, since start: Date?) -> String {
        let name = AgentLabels.name(for: agent)
        guard let start else { return String(format: String(localized: "home.status.working"), name) }
        let minutes = max(1, Int(Date().timeIntervalSince(start) / 60))
        let time = Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 1))
        return String(format: String(localized: "home.status.workingFor"), name, time)
    }

    static func finished(_ agent: String, at end: Date?) -> String {
        let name = AgentLabels.name(for: agent)
        guard let end else { return String(format: String(localized: "home.status.finished"), name) }
        return String(format: String(localized: "home.status.finishedAgo"), name,
                      ago(end))
    }

    static func ago(_ date: Date) -> String {
        (Date().timeIntervalSince(date) < 60 ? Date() : date).formatted(.relative(presentation: .named))
    }
}
