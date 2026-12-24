import Foundation

extension AIUsage {
    public static let claudeTokenExpired = "token-expired"

    private static let claudeLimitLabels = ["session": "5h", "weekly_all": "7d"]
    private static let claudeScopedLimit = "weekly_scoped"
    private static let claudeLegacyWindows = [
        ("five_hour", "5h"), ("seven_day", "7d"), ("seven_day_opus", "7d Opus"), ("seven_day_sonnet", "7d Sonnet"),
    ]

    public static func parseClaude(_ body: Data, now: Date = Date()) -> ProviderUsage? {
        guard let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return nil }
        let limits = (object["limits"] as? [[String: Any]] ?? []).compactMap(claudeLimit)
        let windows = limits.isEmpty ? claudeLegacy(object) : limits
        var usage = ProviderUsage(agent: .claude, status: .ready, windows: windows,
                                  rateLimited: windows.contains { $0.usedPercent >= 100 })
        usage.spend = UsageSpend.claude(object)
        usage.fetchedAt = now
        return usage
    }

    static func claudeSignedInFallback(_ usage: ProviderUsage, signedIn: () -> Bool) -> ProviderUsage {
        guard usage.status == .noAuth, signedIn() else { return usage }
        return ProviderUsage(agent: .claude, status: .unavailable(claudeTokenExpired))
    }

    private static func claudeLimit(_ limit: [String: Any]) -> UsageWindow? {
        guard let kind = limit["kind"] as? String, let label = claudeLimitLabel(kind, limit) else { return nil }
        let percent = number(limit["percent_precise"]) ?? number(limit["percent"]) ?? 0
        return UsageWindow(label: label, usedPercent: percent, resetsAt: date(limit["resets_at"]))
    }

    private static func claudeLimitLabel(_ kind: String, _ limit: [String: Any]) -> String? {
        if let label = claudeLimitLabels[kind] { return label }
        guard kind == claudeScopedLimit else { return nil }
        let scope = limit["scope"] as? [String: Any]
        let model = (scope?["model"] as? [String: Any])?["display_name"] as? String
        let name = model ?? limit["scope_key"] as? String
        return name.flatMap { $0.isEmpty ? nil : "7d \($0.capitalized)" }
    }

    private static func claudeLegacy(_ object: [String: Any]) -> [UsageWindow] {
        claudeLegacyWindows.compactMap { key, label -> UsageWindow? in
            guard let window = object[key] as? [String: Any] else { return nil }
            let percent = number(window["utilization_precise"]) ?? number(window["utilization"]) ?? 0
            return UsageWindow(label: label, usedPercent: percent, resetsAt: date(window["resets_at"]))
        }
    }

    static func number(_ value: Any?) -> Double? {
        value as? Double
    }
}
