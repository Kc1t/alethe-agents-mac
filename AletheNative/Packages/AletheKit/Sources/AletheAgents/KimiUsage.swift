import AletheFoundation
import Foundation

public enum KimiUsage {
    public typealias Send = @Sendable (URLRequest) async -> (Data, Int)?

    struct Stop: Error {
        var status: ProviderUsage.Status
    }

    struct Login: Sendable {
        var base: String
        var token: String
        var credentials: URL
        var original: String
        var oauthHost: String?
        var refreshToken: String?
        var expiresAt: Int?
    }

    static let windowKeys = ["limit_5h", "limit_7d", "limit_month_total", "limit_month_code"]
    static let windowLabels = ["limit_5h": "5h", "limit_7d": "7d"]
    static let defaultBase = "https://api.kimi.com/coding/v1"
    static let trustedBases: Set<String> = ["https://api.kimi.com/coding/v1", "https://api.kimi.ai/coding/v1"]
    static let trustedAuthHosts: Set<String> = ["https://auth.kimi.ai", "https://auth.kimi.com"]
    static let clientID = "17e5f671-d194-4dfb-9706-5516cb48c098"

    public static func usage(homeDirectory: String = NSHomeDirectory(),
                             environment: [String: String] = ProcessInfo.processInfo.environment,
                             now: Date = Date(),
                             send: @escaping Send = { await KimiUsage.send($0) }) async -> ProviderUsage {
        let folder = home(environment: environment, homeDirectory: homeDirectory)
        let resolved = resolve(home: folder, environment: environment)
        if case .failure(let stop) = resolved { return ProviderUsage(agent: .kimi, status: stop.status) }
        guard case .success(let login) = resolved else { return ProviderUsage(agent: .kimi, status: .noAuth) }
        var token = login.token
        if let expiresAt = login.expiresAt, expiresAt <= Int(now.timeIntervalSince1970) + 60 {
            let renewed = await renew(login, now: now, send: send)
            if case .failure(let stop) = renewed { return ProviderUsage(agent: .kimi, status: stop.status) }
            guard case .success(let fresh) = renewed else { return ProviderUsage(agent: .kimi, status: .noAuth) }
            token = fresh
        }
        return await fetch(base: login.base, token: token, now: now, send: send)
    }

    public static func send(_ request: URLRequest) async -> (Data, Int)? {
        await UsageHTTP.send(request)
    }

    public static func parse(_ body: Data, now: Date = Date()) -> ProviderUsage {
        let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let usages = object?["usages"] as? [String: Any] ?? [:]
        let windows = windowKeys.compactMap { key in window(key, usages[key] as? [String: Any]) }
        guard !windows.isEmpty else { return ProviderUsage(agent: .kimi, status: .unavailable("format")) }
        var usage = ProviderUsage(agent: .kimi, status: .ready, windows: windows)
        usage.fetchedAt = now
        return usage
    }

    static func window(_ key: String, _ entry: [String: Any]?) -> UsageWindow? {
        guard let entry, let ratio = ratio(entry["used_ratio"]), ratio.isFinite, ratio >= 0 else { return nil }
        return UsageWindow(label: windowLabels[key] ?? key, usedPercent: ratio * 100,
                           resetsAt: AIUsage.date(entry["reset_time"]))
    }

    static func ratio(_ value: Any?) -> Double? {
        (value as? Double) ?? (value as? String).flatMap { Double($0) }
    }

    static func home(environment: [String: String], homeDirectory: String) -> URL {
        if let custom = UsageHTTP.nonEmpty(environment["KIMI_CODE_HOME"]) { return URL(filePath: custom) }
        return URL(filePath: homeDirectory).appending(path: ".kimi-code")
    }

    static func isTrusted(base: String) -> Bool {
        trustedBases.contains(UsageHTTP.trimmingSlashes(base))
    }

    static func isSafeName(_ name: String) -> Bool {
        !name.isEmpty && name.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_")
        }
    }

    static func resolve(home: URL, environment: [String: String]) -> Result<Login, Stop> {
        let text = (try? String(contentsOf: home.appending(path: "config.toml"), encoding: .utf8)) ?? ""
        guard let config = try? TOMLDocument(parsing: text),
              let provider = config.table(at: ["providers", "managed:kimi-code"]) else {
            return .failure(Stop(status: .noAuth))
        }
        let base = provider["base_url"]?.stringValue ?? defaultBase
        guard isTrusted(base: base) else { return .failure(Stop(status: .unavailable("untrusted address"))) }
        let oauth = provider["oauth"]?.tableValue
        let key = oauth?["key"]?.stringValue ?? "oauth/kimi-code"
        let name = key.hasPrefix("oauth/") ? String(key.dropFirst("oauth/".count)) : key
        guard isSafeName(name) else { return .failure(Stop(status: .noAuth)) }
        let path = home.appending(path: "credentials").appending(path: "\(name).json")
        let original = (try? String(contentsOf: path, encoding: .utf8)) ?? ""
        let credentials = (try? JSONSerialization.jsonObject(with: Data(original.utf8))) as? [String: Any]
        let token = UsageHTTP.nonEmpty(credentials?["access_token"] as? String)
            ?? UsageHTTP.nonEmpty(provider["api_key"]?.stringValue) ?? UsageHTTP.nonEmpty(environment["KIMI_API_KEY"])
        guard let token else { return .failure(Stop(status: .noAuth)) }
        return .success(Login(base: base, token: token, credentials: path, original: original,
                              oauthHost: oauth?["oauth_host"]?.stringValue,
                              refreshToken: credentials?["refresh_token"] as? String,
                              expiresAt: (credentials?["expires_at"] as? Int).flatMap { $0 >= 0 ? $0 : nil }))
    }

    static func renew(_ login: Login, now: Date, send: Send) async -> Result<String, Stop> {
        let fallback = login.base.contains("kimi.ai") ? "https://auth.kimi.ai" : "https://auth.kimi.com"
        let host = UsageHTTP.trimmingSlashes(login.oauthHost ?? fallback)
        guard trustedAuthHosts.contains(host), let refresh = login.refreshToken,
              let url = URL(string: "\(host)/api/oauth/token") else { return .failure(Stop(status: .noAuth)) }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(UsageHTTP.form([("client_id", clientID), ("grant_type", "refresh_token"),
                                                ("refresh_token", refresh)]).utf8)
        guard let (body, status) = await send(request) else { return .failure(Stop(status: .unavailable("network"))) }
        guard (200..<300).contains(status) else { return .failure(Stop(status: .noAuth)) }
        guard let renewed = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
            return .failure(Stop(status: .unavailable("format")))
        }
        guard let access = UsageHTTP.nonEmpty(renewed["access_token"] as? String) else {
            return .failure(Stop(status: .noAuth))
        }
        guard keep(renewed, over: login, now: now) else { return .failure(Stop(status: .unavailable("credentials"))) }
        return .success(access)
    }

    static func keep(_ renewed: [String: Any], over login: Login, now: Date) -> Bool {
        guard var credentials = (try? JSONSerialization.jsonObject(with: Data(login.original.utf8))) as? [String: Any]
        else { return false }
        credentials["access_token"] = renewed["access_token"]
        if renewed["refresh_token"] is String { credentials["refresh_token"] = renewed["refresh_token"] }
        let lifetime = (renewed["expires_in"] as? Int).flatMap { $0 >= 0 ? $0 : nil } ?? 900
        credentials["expires_at"] = Int(now.timeIntervalSince1970) + lifetime
        guard (try? String(contentsOf: login.credentials, encoding: .utf8)) == login.original else { return true }
        guard let bytes = try? JSONSerialization.data(withJSONObject: credentials,
                                                      options: [.sortedKeys, .withoutEscapingSlashes])
        else { return false }
        return UsageCredentialFile.replace(login.credentials, with: bytes)
    }

    static func fetch(base: String, token: String, now: Date, send: Send) async -> ProviderUsage {
        guard let url = URL(string: "\(UsageHTTP.trimmingSlashes(base))/usages") else {
            return ProviderUsage(agent: .kimi, status: .unavailable("format"))
        }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (body, status) = await send(request) else {
            return ProviderUsage(agent: .kimi, status: .unavailable("network"))
        }
        if status == 401 { return ProviderUsage(agent: .kimi, status: .noAuth) }
        guard (200..<300).contains(status) else {
            return ProviderUsage(agent: .kimi, status: .unavailable("HTTP \(status)"))
        }
        return parse(body, now: now)
    }
}
