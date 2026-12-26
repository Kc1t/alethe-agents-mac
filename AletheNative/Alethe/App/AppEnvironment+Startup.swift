import AletheModel
import Foundation

extension AppEnvironment {
    func sweepScrollback(in locations: DataLocations, profiles: ProfileIndexDocument, active: ProfileID,
                         tabs: Set<TabID>) {
        let ids = profiles.profiles.map(\.id)
        let startedAt = Date()
        Task.detached(priority: .utility) {
            ScrollbackSweep.run(in: locations, profiles: ids, active: active, activeTabs: tabs, before: startedAt)
        }
    }

    func followPlanningFolders(of projects: [Project]) {
        let followed = projects.filter { $0.gsdWatcherEnabled == true }
        guard !followed.isEmpty else { return }
        Task {
            for project in followed {
                try? await multiagent.follow(projectID: project.id.rawValue, folder: URL(filePath: project.folder),
                                             by: .projectPreference)
            }
        }
    }

    func offerCrashNoticeThenGreet() {
        let interrupted = locations.map { diagnostics.resume.start(environment: self, folder: $0.logs) } ?? []
        Task {
            let notice = await diagnostics.searchedCrashNotice()
            if notice != nil { diagnostics.resume.offer(interrupted) }
            if notice != nil, editorRequest == nil, Self.showsCrashNotice { editorRequest = .crashNotice }
            greetLaunch()
            offerMcpIntro()
        }
    }
}
