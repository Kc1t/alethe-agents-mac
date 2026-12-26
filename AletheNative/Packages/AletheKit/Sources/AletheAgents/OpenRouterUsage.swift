import Foundation

extension AgentKind {
    public static let openrouter = AgentKind(rawValue: "openrouter")
}

public struct OpenRouterUsage: Hashable, Sendable {
    public enum Status: String, Sendable { case ready, noKey, unavailable }
    public enum Failure: String, Error, Sendable { case auth, network, other }
    public enum Source: String, Sendable { case account, key, budget }

    public struct Account: Hashable, Sendable {
        public var totalCredits: Double
        public var totalUsage: Double
        public var remaining: Double
        public var usedPercent: Double
    }

    public struct KeyUsage: Hashable, Sendable {
        public var label: String
        public var usage: Double
        public var usageDaily: Double
        public var usageWeekly: Double
        public var usageMonthly: Double
        public var limit: Double?
        public var limitRemaining: Double?
        public var limitReset: String?
        public var isFreeTier: Bool
    }

    public struct Budget: Hashable, Sendable {
        public var limitUSD: Double
        public var spendUSD: Double
        public var remainingUSD: Double
        public var resetInterval: String?
        public var resetsAt: String?
    }

    public struct DailySpend: Hashable, Sendable {
        public var date: String
        public var usage: Double
    }

    public struct ModelSpend: Hashable, Sendable {
        public var model: String
        public var usage: Double
        public var requests: Int
    }

    public struct Activity: Hashable, Sendable {
        public var spend7d: Double
        public var spend30d: Double
        public var requests30d: Int
        public var daily: [DailySpend]
        public var topModels: [ModelSpend]
    }

    public struct Headline: Hashable, Sendable {
        public var source: Source
        public var usedPercent: Double
        public var remainingUSD: Double
        public var totalUSD: Double
    }

    public var status: Status
    public var hasAPIKey: Bool
    public var hasManagementKey: Bool
    public var keyError: Failure?
    public var managementError: Failure?
    public var account: Account?
    public var key: KeyUsage?
    public var budget: Budget?
    public var activity: Activity?
    public var headline: Headline?
    public var dailyBurnUSD: Double?
    public var daysLeft: Double?
    public var fetchedAt: Date?

    static let topModelCount = 5

    static func json(_ body: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
    }

    static func number(_ value: Any?) -> Double? {
        (value as? Double).flatMap { $0.isFinite ? $0 : nil }
    }

    static func isManagementKey(_ data: [String: Any]) -> Bool {
        data["is_management_key"] as? Bool == true || data["is_provisioning_key"] as? Bool == true
    }

    static func parseKey(_ body: Data) -> (key: KeyUsage?, budget: Budget?)? {
        guard let data = json(body)?["data"] as? [String: Any] else { return nil }
        let key = isManagementKey(data) ? nil : KeyUsage(
            label: data["label"] as? String ?? "", usage: number(data["usage"]) ?? 0,
            usageDaily: number(data["usage_daily"]) ?? 0, usageWeekly: number(data["usage_weekly"]) ?? 0,
            usageMonthly: number(data["usage_monthly"]) ?? 0, limit: number(data["limit"]),
            limitRemaining: number(data["limit_remaining"]), limitReset: data["limit_reset"] as? String,
            isFreeTier: data["is_free_tier"] as? Bool ?? false)
        return (key, budget(data["effective_budget"] as? [String: Any]))
    }

    static func budget(_ budget: [String: Any]?) -> Budget? {
        guard let budget, let limit = number(budget["limit_usd"]) else { return nil }
        let spend = number(budget["spend_usd"]) ?? 0
        let remaining = max(number(budget["remaining_usd"]) ?? limit - spend, 0)
        return Budget(limitUSD: limit, spendUSD: spend, remainingUSD: remaining,
                      resetInterval: budget["reset_interval"] as? String, resetsAt: budget["resets_at"] as? String)
    }

    static func usedPercent(total: Double, remaining: Double) -> Double {
        guard total > 0 else { return 0 }
        return min(max((total - remaining) / total * 100, 0), 100)
    }

    static func parseCredits(_ body: Data) -> Account? {
        guard let data = json(body)?["data"] as? [String: Any], let total = number(data["total_credits"]),
              let used = number(data["total_usage"]) else { return nil }
        let remaining = max(total - used, 0)
        return Account(totalCredits: total, totalUsage: used, remaining: remaining,
                       usedPercent: usedPercent(total: total, remaining: remaining))
    }

    static func epochDay(_ text: String) -> Int? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 3, let year = parts[0], let month = parts[1], let day = parts[2] else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components) else { return nil }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        return Int((date.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    public static func today(now: Date = Date()) -> Int {
        Int((now.timeIntervalSince1970 / 86_400).rounded(.down))
    }
}
