import Foundation

public struct UsageSpend: Hashable, Sendable {
    public var used: Decimal
    public var limit: Decimal?
    public var currency: String
    public var enabled: Bool
    public var disabledReason: String?

    public init(used: Decimal, limit: Decimal?, currency: String, enabled: Bool, disabledReason: String? = nil) {
        self.used = used
        self.limit = limit
        self.currency = currency
        self.enabled = enabled
        self.disabledReason = disabledReason
    }

    public var percent: Double? {
        guard let limit, limit > 0 else { return nil }
        return Double("\(used / limit * 100)")
    }

    public var isWorthShowing: Bool { enabled || used > 0 || (limit ?? 0) > 0 }

    static func claude(_ object: [String: Any]) -> UsageSpend? {
        if let spend = object["spend"] as? [String: Any], let used = money(spend["used"]) {
            return UsageSpend(used: used.amount, limit: money(spend["limit"])?.amount, currency: used.currency,
                              enabled: spend["enabled"] as? Bool ?? false,
                              disabledReason: spend["disabled_reason"] as? String)
        }
        guard let extra = object["extra_usage"] as? [String: Any] else { return nil }
        let places = extra["decimal_places"] as? Int ?? 2
        func scaled(_ key: String) -> Decimal? {
            (extra[key] as? Double).map { Decimal($0) / pow(10, places) }
        }
        return UsageSpend(used: scaled("used_credits") ?? 0, limit: scaled("monthly_limit"),
                          currency: extra["currency"] as? String ?? "USD",
                          enabled: extra["is_enabled"] as? Bool ?? false,
                          disabledReason: extra["disabled_reason"] as? String)
    }

    private static func money(_ value: Any?) -> (amount: Decimal, currency: String)? {
        guard let money = value as? [String: Any], let minor = money["amount_minor"] as? Int64,
              let currency = money["currency"] as? String else { return nil }
        let exponent = money["exponent"] as? Int ?? 2
        return (Decimal(minor) / pow(10, exponent), currency)
    }
}
