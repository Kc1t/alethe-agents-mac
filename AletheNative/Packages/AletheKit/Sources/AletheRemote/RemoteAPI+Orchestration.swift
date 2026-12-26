import Foundation

extension RemoteAPI {
    static let startableAgents: Set<String> = ["claude", "codex"]
    static let chordGap: Duration = .milliseconds(60)

    func appearanceResponse() async -> RemoteResponse {
        .json(200, encoding: await workspace.appearance().normalized)
    }

    func orchestrationAPI(_ request: RemoteRequest, path: String, sessionID: Int) async -> RemoteResponse {
        if path == "/api/orchestration" {
            let board = await orchestration.boardJobs()
            let folders = await orchestration.sharedProjectFolders()
            return .json(200, encoding: RemoteOrchestration.forDevice(board, sharedFolders: folders))
        } else if path == "/api/open-agent", request.method == "POST" {
            if let refused = await inputGate(sessionID) { return refused }
            return await openAgent(request, sessionID: sessionID)
        }
        return .error(404, "Not found")
    }

    private struct OpenAgentRequest: Decodable {
        var projectId: String
        var agent: String
    }

    private func openAgent(_ request: RemoteRequest, sessionID: Int) async -> RemoteResponse {
        guard let payload = Self.decode(OpenAgentRequest.self, request.body) else { return .badRequest }
        guard Self.startableAgents.contains(payload.agent) else {
            return .error(400, "Only Codex and Claude Code can be started remotely")
        }
        guard await workspace.snapshot().projects.contains(where: { $0.id == payload.projectId }) else {
            return .error(404, "Project not found")
        }
        guard await isStillActive(sessionID) else { return .sessionInactive }
        let event = RemoteOpenAgentEvent(projectID: payload.projectId, agent: payload.agent, deviceID: sessionID,
                                         deviceName: await hub.deviceName(sessionID))
        hub.emit(.openAgent(event))
        RemoteLog.logger.info("device \(sessionID, privacy: .public) asked the desktop to start an agent")
        return .noContent
    }

    func sendQueuedNow(to tab: RemoteSharedTab, sessionID: Int) async -> RemoteResponse {
        guard tab.agent == "claude" else { return .error(400, "Unknown agent control action") }
        do {
            try await terminals.write(terminalID: tab.terminalID, text: "\u{18}")
        } catch {
            return Self.writeFailure(error)
        }
        try? await Task.sleep(for: Self.chordGap)
        guard await isStillActive(sessionID) else { return .sessionInactive }
        return await deliver("\u{13}", to: tab.terminalID, sessionID: sessionID, preview: "Sent the queued message now")
    }

    private func isStillActive(_ sessionID: Int) async -> Bool {
        guard await hub.isEnabled else { return false }
        return await hub.sessionAlive(sessionID)
    }

    private static func writeFailure(_ error: RemoteInputError) -> RemoteResponse {
        if case .notFound = error { return .error(404, "Terminal not found") }
        if case .notRunning = error { return .error(409, "This terminal is not running") }
        return .badRequest
    }
}

extension RemoteResponse {
    static let sessionInactive = RemoteResponse.error(401, "Remote session is no longer active")
}
