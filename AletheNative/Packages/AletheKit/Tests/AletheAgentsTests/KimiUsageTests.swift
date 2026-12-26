@testable import AletheAgents
import Foundation
import Testing

private final class KimiRequests: @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [URLRequest] = []
    private let answers: [String: (Data, Int)]

    init(_ answers: [String: (Data, Int)] = [:]) { self.answers = answers }

    var all: [URLRequest] { lock.withLock { sent } }

    func send(_ request: URLRequest) -> (Data, Int)? {
        lock.withLock { sent.append(request) }
        return answers[request.url?.absoluteString ?? ""]
    }
}

private struct KimiHome {
    let root: URL

    init(config: String?, credentials: String? = nil) throws {
        root = FileManager.default.temporaryDirectory.appending(path: "alethe-kimi-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appending(path: "credentials"),
                                                withIntermediateDirectories: true)
        if let config { try Data(config.utf8).write(to: root.appending(path: "config.toml")) }
        if let credentials { try Data(credentials.utf8).write(to: credentialsURL) }
    }

    var credentialsURL: URL { root.appending(path: "credentials").appending(path: "kimi-code.json") }
    var environment: [String: String] { ["KIMI_CODE_HOME": root.path(percentEncoded: false)] }
}

@Suite struct KimiUsageTests {
    private let config = """
        [providers."managed:kimi-code"]
        base_url = "https://api.kimi.com/coding/v1"
        """
    private let usages = "https://api.kimi.com/coding/v1/usages"
    private let tokenURL = "https://auth.kimi.com/api/oauth/token"
    private let quota = Data(#"{"usages":{"limit_5h":{"used_ratio":0.5}}}"#.utf8)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func read(_ home: KimiHome, _ requests: KimiRequests,
                      environment: [String: String] = [:]) async -> ProviderUsage {
        await KimiUsage.usage(homeDirectory: "/nonexistent", environment: home.environment.merging(environment) { $1 },
                              now: now) { requests.send($0) }
    }

    @Test func parsesLiveQuotaRatiosAndResetTimes() throws {
        let usage = KimiUsage.parse(Data(#"""
            {"usages":{"limit_5h":{"used_ratio":0.25,"reset_time":"2026-09-27T00:00:00Z"},"limit_7d":{"used_ratio":\#
            "0.75"},"limit_month_code":{"used_ratio":1.2}}}
            """#.utf8))
        #expect(usage.status == .ready)
        #expect(usage.windows.map(\.label) == ["5h", "7d", "limit_month_code"])
        #expect(usage.windows.map(\.usedPercent) == [25, 75, 120])
        #expect(usage.windows[0].resetsAt == ISO8601DateFormatter().date(from: "2026-09-27T00:00:00Z"))
        #expect(usage.windows[1].resetsAt == nil)
    }

    @Test func missingQuotaIsUnavailableInsteadOfZero() {
        #expect(KimiUsage.parse(Data("{}".utf8)).status == .unavailable("format"))
        #expect(KimiUsage.parse(Data(#"{"usages":{"limit_5h":{"used_ratio":-1}}}"#.utf8)).windows.isEmpty)
        #expect(!KimiUsage.isTrusted(base: "https://example.com/coding/v1"))
        #expect(KimiUsage.isTrusted(base: "https://api.kimi.ai/coding/v1/"))
    }

    @Test func withoutASignInNothingIsSent() async throws {
        let requests = KimiRequests()
        let homes = [try KimiHome(config: nil), try KimiHome(config: config),
                     try KimiHome(config: config, credentials: #"{"access_token":""}"#)]
        for home in homes { #expect(await read(home, requests).status == .noAuth) }
        #expect(requests.all.isEmpty, "no request without a token")
    }

    @Test func readsTheQuotaWithTheSavedToken() async throws {
        let home = try KimiHome(config: config, credentials: #"{"access_token":"kimi-token","expires_at":1900000000}"#)
        let requests = KimiRequests([usages: (quota, 200)])
        let usage = await read(home, requests)
        #expect(usage.status == .ready)
        #expect(usage.windows.first?.usedPercent == 50)
        let request = try #require(requests.all.first)
        #expect(requests.all.count == 1)
        #expect(request.url?.absoluteString == usages && request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer kimi-token")
    }

    @Test func anAPIKeyOrTheEnvironmentStandsInForTheLogin() async throws {
        let keyed = try KimiHome(config: config + "\napi_key = \"config-key\"")
        let requests = KimiRequests([usages: (quota, 200)])
        #expect(await read(keyed, requests).status == .ready)
        let bare = try KimiHome(config: config)
        #expect(await read(bare, requests, environment: ["KIMI_API_KEY": "env-key"]).status == .ready)
        let tokens = requests.all.map { $0.value(forHTTPHeaderField: "Authorization") }
        #expect(tokens == ["Bearer config-key", "Bearer env-key"])
    }

    @Test func anUntrustedAddressIsNeverContacted() async throws {
        let home = try KimiHome(config: config.replacingOccurrences(of: "api.kimi.com", with: "example.com"),
                                credentials: #"{"access_token":"kimi-token"}"#)
        let requests = KimiRequests()
        #expect(await read(home, requests).status == .unavailable("untrusted address"))
        #expect(requests.all.isEmpty)
    }

    @Test func aRejectedTokenIsNoAuthAndAFailedServiceIsUnavailable() async throws {
        let home = try KimiHome(config: config, credentials: #"{"access_token":"kimi-token"}"#)
        #expect(await read(home, KimiRequests([usages: (Data(), 401)])).status == .noAuth)
        #expect(await read(home, KimiRequests([usages: (Data(), 500)])).status == .unavailable("HTTP 500"))
        #expect(await read(home, KimiRequests()).status == .unavailable("network"))
    }

    @Test func anExpiredLoginIsRenewedAndSaved() async throws {
        let home = try KimiHome(config: config, credentials: #"""
            {"access_token":"old","refresh_token":"refresh+/=","expires_at":1800000030,"extra":"kept"}
            """#)
        let renewed = Data(#"{"access_token":"fresh","refresh_token":"next","expires_in":600}"#.utf8)
        let requests = KimiRequests([tokenURL: (renewed, 200), usages: (quota, 200)])
        #expect(await read(home, requests).status == .ready)
        let sent = requests.all
        #expect(sent.map(\.url?.absoluteString) == [tokenURL, usages])
        #expect(sent.first?.httpMethod == "POST")
        let form = String(bytes: try #require(sent.first?.httpBody), encoding: .utf8)
        #expect(form == "client_id=17e5f671-d194-4dfb-9706-5516cb48c098&grant_type=refresh_token"
            + "&refresh_token=refresh%2B%2F%3D")
        #expect(sent.last?.value(forHTTPHeaderField: "Authorization") == "Bearer fresh")
        let saved = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: home.credentialsURL))
            as? [String: Any])
        #expect(saved["access_token"] as? String == "fresh" && saved["refresh_token"] as? String == "next")
        #expect(saved["expires_at"] as? Int == 1_800_000_600 && saved["extra"] as? String == "kept")
        let path = home.credentialsURL.path(percentEncoded: false)
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        #expect(attributes[.posixPermissions] as? Int == 0o600, "the renewed login stays readable only by its owner")
    }

    @Test func aRefusedRenewalIsNoAuthAndLeavesTheLoginAlone() async throws {
        let original = #"{"access_token":"old","refresh_token":"refresh","expires_at":1}"#
        let home = try KimiHome(config: config, credentials: original)
        let requests = KimiRequests([tokenURL: (Data(), 400)])
        #expect(await read(home, requests).status == .noAuth)
        #expect(requests.all.count == 1, "the quota is not asked for with an expired token")
        #expect(try String(contentsOf: home.credentialsURL, encoding: .utf8) == original)
    }

    @Test func anUntrustedRenewalHostIsNeverContacted() async throws {
        let renewal = "\n[providers.\"managed:kimi-code\".oauth]\noauth_host = \"https://example.com\""
        let home = try KimiHome(config: config + renewal,
                                credentials: #"{"access_token":"old","refresh_token":"refresh","expires_at":1}"#)
        let requests = KimiRequests()
        #expect(await read(home, requests).status == .noAuth)
        #expect(requests.all.isEmpty)
    }
}
