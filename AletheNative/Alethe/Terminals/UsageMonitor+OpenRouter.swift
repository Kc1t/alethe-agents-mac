import AletheAgents
import AletheFoundation
import Foundation

extension UsageMonitor {
    private static let openRouterInterval: TimeInterval = 300

    var openRouterIsDue: Bool {
        allows(.openrouter)
            && Date().timeIntervalSince(lastOpenRouterRefresh ?? .distantPast) >= Self.openRouterInterval
    }

    func refreshOpenRouter() async {
        guard allows(.openrouter), !refreshingOpenRouter, let profile = environment?.profileID?.rawValue else { return }
        refreshingOpenRouter = true
        let secrets = secrets
        let fresh = await reader.reading(.openrouter) {
            let managementKey = try? secrets.string(for: .openrouterManagementKey, profile: profile)
            return await OpenRouterUsage.read(apiKey: nil, managementKey: managementKey)
        }
        refreshingOpenRouter = false
        lastOpenRouterRefresh = Date()
        guard allows(.openrouter), let fresh else { return }
        openRouter = fresh
    }

    func saveOpenRouterManagementKey(_ raw: String) async -> OpenRouterUsage.KeyCheck? {
        guard allows(.openrouter), let profile = environment?.profileID?.rawValue else { return .other }
        let checked = await OpenRouterUsage.checkManagementKey(raw)
        if case .failure(let problem) = checked { return problem }
        guard case .success(let key) = checked else { return .other }
        let secrets = secrets
        let saved = await Task.detached {
            (try? secrets.setString(key, for: .openrouterManagementKey, profile: profile)) != nil
        }.value
        guard saved else { return .other }
        await refreshOpenRouter()
        return nil
    }

    func removeOpenRouterManagementKey() async -> Bool {
        guard let profile = environment?.profileID?.rawValue else { return false }
        let secrets = secrets
        let removed = await Task.detached {
            (try? secrets.delete(.openrouterManagementKey, profile: profile)) != nil
        }.value
        await refreshOpenRouter()
        return removed
    }
}
