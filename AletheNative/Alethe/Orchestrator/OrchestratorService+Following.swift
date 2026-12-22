import AletheOrchestrator

extension OrchestratorService {
    private static let followInterval = Duration.seconds(2)

    func followAgents() {
        guard following == nil, followed.isWaiting else { return }
        following = Task { [weak self] in
            while let self, !Task.isCancelled, self.followed.isWaiting, let control = self.workspaceControl() {
                await control.refreshNews()
                await control.wakePlanners()
                try? await Task.sleep(for: Self.followInterval)
            }
            self?.stopFollowing()
        }
    }

    func stopFollowing() {
        following?.cancel()
        following = nil
        if workspaceControl() == nil { followed.forgetAll() }
    }
}
