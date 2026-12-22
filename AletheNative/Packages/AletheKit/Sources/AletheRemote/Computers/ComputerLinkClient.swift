import AletheIntegrations
import Foundation

public struct ComputerLinkClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (status: Int, body: Data)

    public static let callTimeout: TimeInterval = 40
    static let helloTimeout: TimeInterval = 4
    static let nonceLength = 24

    private let store: LinkedComputerStore
    private let identity: ComputerIdentity
    private let ownURL: @Sendable () async -> String?
    private let transport: Transport

    public init(store: LinkedComputerStore, identity: ComputerIdentity, ownURL: @escaping @Sendable () async -> String?,
                transport: @escaping Transport = Self.network) {
        self.store = store
        self.identity = identity
        self.ownURL = ownURL
        self.transport = transport
    }

    public func link(_ text: String) async throws(ComputerLinkError) -> LinkedComputer {
        let (address, token) = try Self.parsed(text)
        let sealed = ComputerLinkBox(secret: token, purpose: .pair)
        var asked: OrderedJSONObject = ["from": .string(store.machineID), "name": .string(identity.name)]
        asked["platform"] = .string(identity.platform)
        asked["url"] = await ownURL().map { .string($0) } ?? .null
        let answer = try await post(Post(url: "\(address)/api/computers/pair", name: address, sealed: sealed), asked)
        guard let id = answer["id"]?.stringValue, let secret = answer["secret"]?.stringValue,
              let other = answer["computer"]?.objectValue, let machine = other["machineId"]?.stringValue else {
            throw ComputerLinkError(.unsupported, "the Alethe there answered something this version does not know")
        }
        let named = ComputerIdentity(name: other["name"]?.stringValue ?? "",
                                     platform: other["platform"]?.stringValue ?? "")
        let computer = LinkedComputer(id: id, machineId: machine, name: named.name, platform: named.platform,
                                      url: address, linkedAt: Date(), secret: secret)
        try store.add(computer)
        return computer
    }

    public func call(_ computer: LinkedComputer, tool: String, arguments: OrderedJSONObject = [:],
                     timeout: TimeInterval = Self.callTimeout) async throws(ComputerLinkError) -> OrderedJSON {
        guard let address = computer.url else {
            throw ComputerLinkError(.unreachable, "\(computer.name) has no known address: link it again from there")
        }
        let nonce = RemoteText.randomToken(length: Self.nonceLength)
        var asked: OrderedJSONObject = ["from": .string(store.machineID), "nonce": .string(nonce)]
        asked["tool"] = .string(tool)
        asked["url"] = await ownURL().map { .string($0) } ?? .null
        asked["time"] = .integer(Int(Date().timeIntervalSince1970 * 1_000))
        asked["arguments"] = .object(arguments)
        let sealed = ComputerLinkBox(secret: computer.secret, purpose: .call)
        let answer = try await post(Post(url: "\(address)/api/computers/call", name: computer.name, sealed: sealed,
                                         link: computer.id, timeout: timeout), asked)
        guard answer["nonce"]?.stringValue == nonce else {
            throw ComputerLinkError(.refused, "\(computer.name) answered a different call")
        }
        if let error = answer["error"]?.stringValue { throw ComputerLinkError(.refused, "\(computer.name): \(error)") }
        return answer["result"] ?? .object([:])
    }

    public func allowsControl(_ computer: LinkedComputer) async -> Bool? {
        let reply = try? await call(computer, tool: ComputerLinkHost.hello, timeout: Self.helloTimeout)
        return reply.map { $0.objectValue?["allowsControl"]?.boolValue == true }
    }

    public func remove(_ computer: LinkedComputer) async {
        store.remove(computer.id)
        _ = try? await call(computer, tool: ComputerLinkHost.goodbye, timeout: Self.helloTimeout)
    }

    private struct Post {
        var url: String
        var name: String
        var sealed: ComputerLinkBox
        var link: String?
        var timeout = ComputerLinkClient.callTimeout
    }

    private func post(_ post: Post, _ asked: OrderedJSONObject) async throws(ComputerLinkError) -> OrderedJSONObject {
        guard let target = URL(string: post.url), let box = try? post.sealed.seal(asked, .request) else {
            throw ComputerLinkError(.invalidLink, "that is not a link from another Alethe")
        }
        var envelope: OrderedJSONObject = ["box": .string(box)]
        envelope["id"] = post.link.map { .string($0) }
        var request = URLRequest(url: target, timeoutInterval: post.timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(OrderedJSON.object(envelope).compactRendered().utf8)
        guard (request.httpBody?.count ?? 0) <= RemoteLimits.maxBody else {
            throw ComputerLinkError(.refused, "that is too long to send to another computer")
        }
        let answer: (status: Int, body: Data)
        do { answer = try await transport(request) } catch {
            throw ComputerLinkError(.unreachable, "\(post.name) did not answer: Alethe must be open there, with remote control on")
        }
        guard answer.status == 200 else { throw Self.failure(answer.status, answer.body, name: post.name) }
        guard let text = try? OrderedJSON.parse(answer.body).objectValue?["box"]?.stringValue,
              let opened = post.sealed.open(text, .reply) else {
            throw ComputerLinkError(.refused, "the answer from \(post.name) could not be verified")
        }
        return opened
    }

    private static func failure(_ status: Int, _ body: Data, name: String) -> ComputerLinkError {
        let said = (try? OrderedJSON.parse(body).objectValue?["error"]?.stringValue) ?? "error \(status)"
        let reasons: [Int: ComputerLinkError.Reason] = [401: .expiredLink, 404: .unsupported, 409: .limitReached]
        return ComputerLinkError(reasons[status] ?? .refused, "\(name) refused it: \(said)")
    }

    static func parsed(_ text: String) throws(ComputerLinkError) -> (address: String, token: String) {
        let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines))
        let token = parts?.queryItems?.first { $0.name == "pair" }?.value
        guard let parts, parts.scheme == "http", let host = parts.host, let port = parts.port,
              let token, !token.isEmpty,
              RemoteHost.normalizedIP(host) != nil else {
            throw ComputerLinkError(.invalidLink, "that is not a link from another Alethe")
        }
        return ("http://\(host):\(port)", token)
    }

    public static let network: Transport = { request in
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (http.statusCode, data)
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()
}
