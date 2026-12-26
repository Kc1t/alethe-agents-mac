import Foundation

extension OpenRouterUsage {
    public typealias Reply = Result<Data, Failure>
    public typealias Send = @Sendable (URLRequest) async -> Reply

    public enum KeyCheck: String, Error, Sendable { case invalidFormat, rejected, network, other, notManagement }

    struct Replies {
        var hasAPIKey: Bool
        var hasManagementKey: Bool
        var key: Reply?
        var credits: Reply?
        var activity: Reply?
    }

    struct KeyPart {
        var key: KeyUsage?
        var budget: Budget?
        var error: Failure?
    }

    static let baseURL = "https://openrouter.ai/api/v1"
    static let maximumKeyLength = 512
    static let keyChecks: [Failure: KeyCheck] = [.auth: .rejected, .network: .network, .other: .other]

    public static func read(apiKey: String?, managementKey: String?, today: Int = OpenRouterUsage.today(),
                            send: @escaping Send = { await OpenRouterUsage.send($0) }) async -> OpenRouterUsage {
        async let key = fetch("/key", apiKey, send)
        async let credits = fetch("/credits", managementKey, send)
        async let activity = fetch("/activity", managementKey, send)
        let replies = Replies(hasAPIKey: apiKey != nil, hasManagementKey: managementKey != nil,
                              key: await key, credits: await credits, activity: await activity)
        return assemble(replies, today: today)
    }

    public static func checkManagementKey(_ raw: String, send: @escaping Send = { await OpenRouterUsage.send($0) })
        async -> Result<String, KeyCheck> {
        guard let key = validKey(raw) else { return .failure(.invalidFormat) }
        guard let request = request("/key", key: key) else { return .failure(.other) }
        let reply = await send(request)
        if case .failure(let error) = reply { return .failure(keyChecks[error] ?? .other) }
        guard case .success(let body) = reply, let data = json(body)?["data"] as? [String: Any], isManagementKey(data)
        else { return .failure(.notManagement) }
        return .success(key)
    }

    static func validKey(_ raw: String) -> String? {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let unusable = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        guard !key.isEmpty, key.utf8.count <= maximumKeyLength,
              !key.unicodeScalars.contains(where: unusable.contains) else { return nil }
        return key
    }

    static func fetch(_ path: String, _ key: String?, _ send: Send) async -> Reply? {
        guard let key else { return nil }
        guard let request = request(path, key: key) else { return .failure(.other) }
        return await send(request)
    }

    static func request(_ path: String, key: String) -> URLRequest? {
        guard let url = URL(string: baseURL + path) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("Alethe", forHTTPHeaderField: "X-Title")
        return request
    }

    public static func send(_ request: URLRequest) async -> Reply {
        guard let (data, status) = await UsageHTTP.send(request) else { return .failure(.network) }
        return reply(data, status: status)
    }

    static func reply(_ data: Data, status: Int) -> Reply {
        if (200..<300).contains(status) { return .success(data) }
        if status == 401 || status == 403 { return .failure(.auth) }
        return .failure(status == 408 || status == 504 ? .network : .other)
    }

    static func assemble(_ replies: Replies, today: Int, now: Date = Date()) -> OpenRouterUsage {
        let keyed = keyPart(replies.key)
        let credits = accountPart(replies.credits)
        let recent = activityPart(replies.activity, today: today)
        let top = headline(account: credits.account, key: keyed.key, budget: keyed.budget)
        let burn = dailyBurn(activity: recent.activity, key: keyed.key)
        var daysLeft: Double?
        if let top, let burn, top.remainingUSD > 0, burn > 0 { daysLeft = top.remainingUSD / burn }
        let known = credits.account != nil || keyed.key != nil || keyed.budget != nil || recent.activity != nil
        let noKeys = !replies.hasAPIKey && !replies.hasManagementKey
        return OpenRouterUsage(status: known ? .ready : noKeys ? .noKey : .unavailable, hasAPIKey: replies.hasAPIKey,
                               hasManagementKey: replies.hasManagementKey, keyError: keyed.error,
                               managementError: credits.error ?? recent.error, account: credits.account,
                               key: keyed.key, budget: keyed.budget, activity: recent.activity, headline: top,
                               dailyBurnUSD: burn, daysLeft: daysLeft, fetchedAt: now)
    }

    static func keyPart(_ reply: Reply?) -> KeyPart {
        guard let reply else { return KeyPart() }
        if case .failure(let error) = reply { return KeyPart(error: error) }
        guard let body = try? reply.get(), let parsed = parseKey(body) else { return KeyPart(error: .other) }
        return KeyPart(key: parsed.key, budget: parsed.budget)
    }

    static func accountPart(_ reply: Reply?) -> (account: Account?, error: Failure?) {
        guard let reply else { return (nil, nil) }
        if case .failure(let error) = reply { return (nil, error) }
        guard let body = try? reply.get(), let account = parseCredits(body) else { return (nil, .other) }
        return (account, nil)
    }

    static func activityPart(_ reply: Reply?, today: Int) -> (activity: Activity?, error: Failure?) {
        guard let reply else { return (nil, nil) }
        if case .failure(let error) = reply { return (nil, error) }
        return ((try? reply.get()).flatMap { parseActivity($0, today: today) }, nil)
    }

    static func parseActivity(_ body: Data, today: Int) -> Activity? {
        guard let rows = json(body)?["data"] as? [Any] else { return nil }
        var tally = OpenRouterActivityTally()
        for row in rows { tally.add(row as? [String: Any] ?? [:], today: today) }
        return tally.activity
    }

    static func headline(account: Account?, key: KeyUsage?, budget: Budget?) -> Headline? {
        var candidates: [Headline] = []
        if let account, account.totalCredits > 0 {
            candidates.append(line(.account, remaining: account.remaining, total: account.totalCredits))
        }
        if let key, let limit = key.limit, limit > 0 {
            candidates.append(line(.key, remaining: key.limitRemaining ?? limit - key.usage, total: limit))
        }
        if let budget, budget.limitUSD > 0 {
            candidates.append(line(.budget, remaining: budget.remainingUSD, total: budget.limitUSD))
        }
        return candidates.min { $0.remainingUSD < $1.remainingUSD }
    }

    static func line(_ source: Source, remaining: Double, total: Double) -> Headline {
        let left = max(remaining, 0)
        return Headline(source: source, usedPercent: usedPercent(total: total, remaining: left), remainingUSD: left,
                        totalUSD: total)
    }

    static func dailyBurn(activity: Activity?, key: KeyUsage?) -> Double? {
        guard let weekly = activity.map(\.spend7d) ?? key?.usageWeekly else { return nil }
        let burn = weekly / 7
        return burn > 0 ? burn : nil
    }
}

struct OpenRouterActivityTally {
    var spend7d = 0.0
    var spend30d = 0.0
    var requests = 0
    var daily: [String: Double] = [:]
    var models: [String: OpenRouterUsage.ModelSpend] = [:]

    mutating func add(_ row: [String: Any], today: Int) {
        let usage = OpenRouterUsage.number(row["usage"]) ?? 0
        let count = (row["requests"] as? Int).flatMap { $0 >= 0 ? $0 : nil } ?? 0
        spend30d += usage
        requests += count
        if let date = row["date"] as? String {
            let day = String(date.prefix(10))
            daily[day, default: 0] += usage
            if let number = OpenRouterUsage.epochDay(day), number < today, number >= today - 7 { spend7d += usage }
        }
        if let model = row["model"] as? String {
            models[model, default: OpenRouterUsage.ModelSpend(model: model, usage: 0, requests: 0)].usage += usage
            models[model]?.requests += count
        }
    }

    var activity: OpenRouterUsage.Activity {
        let ranked = models.values.sorted { $0.usage == $1.usage ? $0.model < $1.model : $0.usage > $1.usage }
        return OpenRouterUsage.Activity(
            spend7d: spend7d, spend30d: spend30d, requests30d: requests,
            daily: daily.keys.sorted().map { OpenRouterUsage.DailySpend(date: $0, usage: daily[$0] ?? 0) },
            topModels: Array(ranked.prefix(OpenRouterUsage.topModelCount)))
    }
}
