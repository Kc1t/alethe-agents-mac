@testable import AletheAgents
import Foundation
import Testing

struct ClaudeUsageTests {
    private static let current = Data(#"""
        {"five_hour":{"utilization":17.0,"utilization_precise":16.6,"resets_at":"2026-12-22T05:30:00+00:00"},
         "seven_day":{"utilization":35.0,"utilization_precise":34.7,"resets_at":"2026-12-27T14:00:00+00:00"},
         "seven_day_opus":null,
         "extra_usage":{"is_enabled":false,"monthly_limit":55000,"used_credits":0.0,"currency":"BRL",
                        "decimal_places":2,"disabled_reason":"out_of_credits"},
         "limits":[
           {"kind":"session","percent":17,"percent_precise":16.6,"resets_at":"2026-12-22T05:30:00+00:00"},
           {"kind":"weekly_all","percent":35,"percent_precise":34.7,"resets_at":"2026-12-27T14:00:00+00:00"},
           {"kind":"weekly_scoped","percent":0,"percent_precise":0.0,"resets_at":"2026-12-27T14:00:00+00:00",
            "scope":{"model":{"id":null,"display_name":"Fable"},"surface":null},"scope_key":"fable"},
           {"kind":"something_new","percent":3}
         ],
         "spend":{"used":{"amount_minor":1234,"currency":"BRL","exponent":2},
                  "limit":{"amount_minor":55000,"currency":"BRL","exponent":2},
                  "enabled":true,"disabled_reason":null}}
        """#.utf8)

    @Test func limitsGivePreciseWindowsIncludingModelScopedWeekly() throws {
        let fetched = Date(timeIntervalSince1970: 1_800_000_000)
        let usage = try #require(AIUsage.parseClaude(Self.current, now: fetched))
        #expect(usage.windows.map(\.label) == ["5h", "7d", "7d Fable"])
        #expect(usage.windows.map(\.usedPercent) == [16.6, 34.7, 0])
        #expect(usage.windows.allSatisfy { $0.resetsAt != nil })
        #expect(!usage.rateLimited)
        #expect(usage.fetchedAt == fetched)
    }

    @Test func spendReadsMinorUnitsWithCurrency() throws {
        let spend = try #require(AIUsage.parseClaude(Self.current)?.spend)
        #expect(spend.used == Decimal(string: "12.34"))
        #expect(spend.limit == 550)
        #expect(spend.currency == "BRL")
        #expect(spend.enabled)
        #expect(spend.disabledReason == nil)
        #expect(abs((spend.percent ?? 0) - 2.2436) < 0.001)
        #expect(spend.isWorthShowing)
    }

    @Test func extraUsageIsTheSpendFallback() throws {
        let body = Data(#"""
            {"five_hour":{"utilization":5},"extra_usage":{"is_enabled":false,"monthly_limit":55000,
             "used_credits":250.0,"currency":"BRL","decimal_places":2,"disabled_reason":"out_of_credits"}}
            """#.utf8)
        let spend = try #require(AIUsage.parseClaude(body)?.spend)
        #expect(spend.used == Decimal(string: "2.5"))
        #expect(spend.limit == 550)
        #expect(!spend.enabled)
        #expect(spend.disabledReason == "out_of_credits")
    }

    @Test func legacyWindowsPreferPreciseUtilization() throws {
        let body = Data(#"""
            {"five_hour":{"utilization":42,"utilization_precise":41.7},"seven_day":{"utilization":100},
             "seven_day_opus":null,"seven_day_sonnet":{"utilization":12.5}}
            """#.utf8)
        let usage = try #require(AIUsage.parseClaude(body))
        #expect(usage.windows.map(\.label) == ["5h", "7d", "7d Sonnet"])
        #expect(usage.windows.map(\.usedPercent) == [41.7, 100, 12.5])
        #expect(usage.rateLimited)
        #expect(usage.spend == nil)
    }

    @Test func expiredTokenKeepsTheReadingInsteadOfSigningOut() {
        let signedOut = ProviderUsage(agent: .claude, status: .noAuth)
        let expired = AIUsage.claudeSignedInFallback(signedOut, signedIn: { true })
        #expect(expired.status == .unavailable(AIUsage.claudeTokenExpired))
        #expect(AIUsage.claudeSignedInFallback(signedOut, signedIn: { false }) == signedOut)
        let good = ProviderUsage(agent: .claude, status: .ready,
                                 windows: [UsageWindow(label: "5h", usedPercent: 42, resetsAt: nil)])
        #expect(AIUsage.claudeSignedInFallback(good, signedIn: { true }) == good)
        #expect(AIUsage.retainedReading(previous: good, fresh: expired) == good)
    }
}
