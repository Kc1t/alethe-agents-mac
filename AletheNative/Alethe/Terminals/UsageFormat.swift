import AletheAgents
import Foundation

enum UsageFormat {
    static func number(_ percent: Double) -> String {
        percent.formatted(.number.precision(.fractionLength(0...1)))
    }

    static func percent(_ percent: Double) -> String {
        "\(number(percent))%"
    }

    static func money(_ amount: Decimal, currency: String) -> String {
        amount.formatted(.currency(code: currency))
    }

    static func spend(_ spend: UsageSpend) -> String {
        let used = money(spend.used, currency: spend.currency)
        guard let limit = spend.limit else { return used }
        return "\(used) / \(money(limit, currency: spend.currency))"
    }

    static func spendState(_ spend: UsageSpend) -> String {
        if spend.enabled { return String(localized: "usage.spend.on") }
        if spend.disabledReason == "out_of_credits" { return String(localized: "usage.spend.noCredits") }
        return String(localized: "usage.spend.off")
    }

    static func updated(_ date: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        let relative = now.timeIntervalSince(date) < 60
            ? String(localized: "usage.updated.now") : formatter.localizedString(for: date, relativeTo: now)
        return String(format: String(localized: "usage.updated"), relative)
    }

    static func windowName(_ label: String) -> String {
        if label == "limit_month_total" { return String(localized: "usage.kimi.monthlyTotal") }
        if label == "limit_month_code" { return String(localized: "usage.kimi.monthlyCode") }
        return label == "month" ? String(localized: "usage.opencode.monthly") : label
    }

    static func usd(_ value: Double) -> String {
        let small = value.magnitude > 0 && value.magnitude < 0.01
        return String(format: small ? "$%.4f" : "$%.2f", value)
    }

    static func staleReason(_ reason: String?) -> String? {
        guard let reason else { return nil }
        if reason == AIUsage.claudeTokenExpired { return String(localized: "usage.stale.tokenExpired") }
        return String(format: String(localized: "usage.unavailable"), reason)
    }
}
