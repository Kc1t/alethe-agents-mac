@testable import AletheAgents
import Foundation
import Testing

private final class OpenRouterRequests: @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [URLRequest] = []
    private let answers: [String: OpenRouterUsage.Reply]

    init(_ answers: [String: OpenRouterUsage.Reply] = [:]) { self.answers = answers }

    var all: [URLRequest] { lock.withLock { sent } }

    func send(_ request: URLRequest) -> OpenRouterUsage.Reply {
        lock.withLock { sent.append(request) }
        return answers[request.url?.path(percentEncoded: false) ?? ""] ?? .failure(.network)
    }
}

@Suite struct OpenRouterUsageTests {
    private let key = Data(#"""
        {"data":{"label":"sk-or-v1-au7...890","usage":25.5,"usage_daily":1.5,"usage_weekly":14,"usage_monthly":25.5,\#
        "limit":100,"limit_remaining":74.5,"limit_reset":"monthly","is_free_tier":false,"is_management_key":false,\#
        "is_provisioning_key":false,"effective_budget":{"limit_usd":50,"spend_usd":32.5,"remaining_usd":17.5,\#
        "reset_interval":"weekly","resets_at":"2026-10-12T00:00:00.000Z"}}}
        """#.utf8)
    private let credits = Data(#"{"data":{"total_credits":100.5,"total_usage":25.75}}"#.utf8)

    private func day(_ text: String) throws -> Int { try #require(OpenRouterUsage.epochDay(text)) }

    @Test func keyRepliesCarrySpendLimitAndBudget() throws {
        let parsed = try #require(OpenRouterUsage.parseKey(key))
        let usage = try #require(parsed.key)
        #expect(usage.label == "sk-or-v1-au7...890" && usage.usageWeekly == 14)
        #expect(usage.limit == 100 && usage.limitRemaining == 74.5 && usage.limitReset == "monthly")
        let budget = try #require(parsed.budget)
        #expect(budget.remainingUSD == 17.5 && budget.resetInterval == "weekly")
    }

    @Test func aKeyWithoutLimitOrBudgetReadsAsNone() throws {
        let body = #"{"data":{"label":"x","usage":3,"limit":null,"limit_remaining":null,"effective_budget":null}}"#
        let parsed = try #require(OpenRouterUsage.parseKey(Data(body.utf8)))
        let usage = try #require(parsed.key)
        #expect(usage.limit == nil && usage.limitRemaining == nil)
        #expect(parsed.budget == nil)
        #expect(OpenRouterUsage.parseKey(Data("not json".utf8)) == nil)
    }

    @Test func managementKeysHaveNoKeyUsage() throws {
        let management = Data(#"{"data":{"label":"m","is_management_key":true,"usage":0}}"#.utf8)
        #expect(try #require(OpenRouterUsage.parseKey(management)).key == nil)
        let provisioning = Data(#"{"data":{"label":"m","is_provisioning_key":true}}"#.utf8)
        #expect(try #require(OpenRouterUsage.parseKey(provisioning)).key == nil)
    }

    @Test func creditsGiveTheBalance() throws {
        let account = try #require(OpenRouterUsage.parseCredits(credits))
        #expect(account.remaining == 74.75)
        #expect((account.usedPercent - 25.62).magnitude < 0.01)
        let overspent = Data(#"{"data":{"total_credits":10,"total_usage":12}}"#.utf8)
        let spent = try #require(OpenRouterUsage.parseCredits(overspent))
        #expect(spent.remaining == 0 && spent.usedPercent == 100)
        #expect(OpenRouterUsage.parseCredits(Data(#"{"data":{}}"#.utf8)) == nil)
    }

    @Test func activitySumsDaysWeekAndModels() throws {
        let body = Data(#"""
            {"data":[{"date":"2026-10-15","model":"a/x","usage":1.0,"requests":2},\#
            {"date":"2026-10-15","model":"b/y","usage":3.0,"requests":1},\#
            {"date":"2026-10-09","model":"a/x","usage":0.5,"requests":4},\#
            {"date":"2026-10-08","model":"c/z","usage":2.0,"requests":1},\#
            {"date":"2026-10-16","model":"c/z","usage":9.0,"requests":1}]}
            """#.utf8)
        let activity = try #require(OpenRouterUsage.parseActivity(body, today: try day("2026-10-16")))
        #expect(activity.spend7d == 4.5, "10-09 to 10-15; 10-08 is outside and today is not over")
        #expect(activity.spend30d == 15.5 && activity.requests30d == 9)
        #expect(activity.daily.first?.date == "2026-10-08" && activity.daily[2].usage == 4)
        #expect(activity.topModels.map(\.model) == ["c/z", "b/y", "a/x"])
        #expect(activity.topModels[2].requests == 6)
    }

    @Test func topModelsAreCapped() throws {
        let rows = (0..<8).map { #"{"date":"2026-10-15","model":"m\#($0)","usage":\#($0),"requests":1}"# }
        let body = Data(#"{"data":[\#(rows.joined(separator: ","))]}"#.utf8)
        let activity = try #require(OpenRouterUsage.parseActivity(body, today: try day("2026-10-16")))
        #expect(activity.topModels.count == OpenRouterUsage.topModelCount)
        #expect(activity.topModels.first?.model == "m7")
    }

    @Test func theHeadlineIsTheCapWithLeastLeft() throws {
        let account = try #require(OpenRouterUsage.parseCredits(credits))
        let parsed = try #require(OpenRouterUsage.parseKey(key))
        let line = try #require(OpenRouterUsage.headline(account: account, key: parsed.key, budget: parsed.budget))
        #expect(line.source == .budget && line.remainingUSD == 17.5 && line.usedPercent == 65)
        #expect(OpenRouterUsage.headline(account: account, key: parsed.key, budget: nil)?.source == .key)
        #expect(OpenRouterUsage.headline(account: account, key: nil, budget: nil)?.source == .account)
        #expect(OpenRouterUsage.headline(account: nil, key: nil, budget: nil) == nil)
    }

    @Test func burnAndDaysLeftFollowTheWeek() throws {
        let parsed = try #require(OpenRouterUsage.parseKey(key))
        #expect(OpenRouterUsage.dailyBurn(activity: nil, key: parsed.key) == 2)
        let replies = OpenRouterUsage.Replies(hasAPIKey: true, hasManagementKey: false, key: .success(key))
        let usage = OpenRouterUsage.assemble(replies, today: 0)
        #expect(usage.dailyBurnUSD == 2 && usage.daysLeft == 17.5 / 2)
        let idle = OpenRouterUsage.Activity(spend7d: 0, spend30d: 1, requests30d: 1, daily: [], topModels: [])
        #expect(OpenRouterUsage.dailyBurn(activity: idle, key: parsed.key) == nil, "activity wins over the key")
    }

    @Test func statusReflectsKeysAndReplies() {
        #expect(OpenRouterUsage.assemble(.init(hasAPIKey: false, hasManagementKey: false), today: 0).status == .noKey)
        let failed = OpenRouterUsage.assemble(.init(hasAPIKey: true, hasManagementKey: true, key: .failure(.auth),
                                                    credits: .failure(.network), activity: .failure(.other)), today: 0)
        #expect(failed.status == .unavailable && failed.keyError == .auth && failed.managementError == .network)
        let ready = OpenRouterUsage.assemble(.init(hasAPIKey: false, hasManagementKey: true, credits: .success(credits),
                                                   activity: .success(Data(#"{"data":[]}"#.utf8))), today: 0)
        #expect(ready.status == .ready && ready.headline?.source == .account && ready.daysLeft == nil)
    }

    @Test func repliesAreSortedByWhatWentWrong() {
        #expect(OpenRouterUsage.reply(Data(), status: 200) == .success(Data()))
        #expect([401, 403].map { OpenRouterUsage.reply(Data(), status: $0) } == [.failure(.auth), .failure(.auth)])
        #expect([408, 504, 500].map { OpenRouterUsage.reply(Data(), status: $0) }
            == [.failure(.network), .failure(.network), .failure(.other)])
    }

    @Test func withoutKeysNothingIsSent() async {
        let requests = OpenRouterRequests()
        let usage = await OpenRouterUsage.read(apiKey: nil, managementKey: nil, today: 0) { requests.send($0) }
        #expect(usage.status == .noKey)
        #expect(requests.all.isEmpty)
    }

    @Test func eachKeyReachesOnlyItsOwnRoutes() async {
        let requests = OpenRouterRequests(["/api/v1/key": .success(key), "/api/v1/credits": .success(credits),
                                           "/api/v1/activity": .success(Data(#"{"data":[]}"#.utf8))])
        let usage = await OpenRouterUsage.read(apiKey: "api-key", managementKey: "management-key", today: 0) {
            requests.send($0)
        }
        #expect(usage.status == .ready && usage.hasAPIKey && usage.hasManagementKey)
        let byPath = Dictionary(uniqueKeysWithValues: requests.all.map {
            ($0.url?.absoluteString ?? "", $0.value(forHTTPHeaderField: "Authorization") ?? "")
        })
        #expect(byPath == ["https://openrouter.ai/api/v1/key": "Bearer api-key",
                           "https://openrouter.ai/api/v1/credits": "Bearer management-key",
                           "https://openrouter.ai/api/v1/activity": "Bearer management-key"])
        #expect(requests.all.allSatisfy { $0.value(forHTTPHeaderField: "X-Title") == "Alethe" })
    }

    @Test func onlyAManagementKeyIsAccepted() async {
        let none = OpenRouterRequests()
        #expect(await OpenRouterUsage.checkManagementKey(" \n ") { none.send($0) } == .failure(.invalidFormat))
        #expect(await OpenRouterUsage.checkManagementKey("a b") { none.send($0) } == .failure(.invalidFormat))
        #expect(none.all.isEmpty, "a malformed key is never sent")
        let regular = OpenRouterRequests(["/api/v1/key": .success(key)])
        #expect(await OpenRouterUsage.checkManagementKey("sk-or-v1-x") { regular.send($0) } == .failure(.notManagement))
        let rejected = OpenRouterRequests(["/api/v1/key": .failure(.auth)])
        #expect(await OpenRouterUsage.checkManagementKey("sk-or-v1-x") { rejected.send($0) } == .failure(.rejected))
        let answer = Data(#"{"data":{"is_management_key":true}}"#.utf8)
        let management = OpenRouterRequests(["/api/v1/key": .success(answer)])
        let saved = await OpenRouterUsage.checkManagementKey(" sk-or-v1-m\n") { management.send($0) }
        #expect(saved == .success("sk-or-v1-m"), "the key is kept without the spaces around it")
    }
}
