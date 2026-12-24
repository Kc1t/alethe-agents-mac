import AletheIntegrations
import Foundation

public struct ComputerLinkClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (status: Int, body: Data)

    struct Patience: Sendable {
        var limit = Duration.seconds(40)
        var attempt = Duration.seconds(20)
        var pause = Duration.seconds(1)
    }

    static let helloTimeout = Duration.seconds(4)
    static let nonceLength = 24
    static let changingTools: Set<String> = [
        "alethe_open_project", "alethe_open_grid", "alethe_describe", "alethe_create_folder",
        "alethe_open_terminal", "alethe_prompt_terminal", "alethe_suspend_terminals", "alethe_resume_terminal",
    ]

    private let store: LinkedComputerStore
    private let identity: ComputerIdentity
    private let ownURL: @Sendable () async -> String?
    let transport: Transport
    var gate: ComputerLinkGate?
    var patience = Patience()

    public init(store: LinkedComputerStore, identity: ComputerIdentity, ownURL: @escaping @Sendable () async -> String?,
                transport: @escaping Transport = Self.network, gate: ComputerLinkGate? = nil) {
        self.store = store
        self.identity = identity.resolvingLocalName()
        self.ownURL = ownURL
        self.transport = transport
        self.gate = gate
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
        try await keep(computer)
        return computer
    }

    func keep(_ computer: LinkedComputer) async throws(ComputerLinkError) {
        do throws(ComputerLinkError) {
            guard let gate else {
                try store.add(computer)
                return
            }
            try gate.whileEnabled { () throws(ComputerLinkError) in try store.add(computer) }
        } catch {
            _ = try? await ask(computer, Question(tool: ComputerLinkHost.goodbye), within: Self.helloTimeout)
            throw error
        }
    }

    public func call(
        _ computer: LinkedComputer, tool: String, arguments: OrderedJSONObject = [:]
    ) async throws(ComputerLinkError) -> OrderedJSON {
        let isChange = Self.changingTools.contains(tool)
        let request = isChange ? RemoteText.randomToken(length: Self.nonceLength) : nil
        let question = Question(tool: tool, arguments: arguments, request: request)
        let deadline = ContinuousClock.now + patience.limit
        var hasArrived = false
        while true {
            do throws(ComputerLinkError) {
                return try await ask(computer, question, within: min(deadline - .now, patience.attempt))
            } catch {
                hasArrived = hasArrived || error.reason == .unanswered
                guard hasArrived, error.isSilence, !Task.isCancelled else { throw error }
                guard ContinuousClock.now + patience.pause < deadline else {
                    throw isChange ? Self.mayHaveRun(computer.name) : error
                }
            }
            try? await Task.sleep(for: patience.pause)
        }
    }

    public func allowsControl(_ computer: LinkedComputer) async throws(ComputerLinkError) -> Bool {
        let reply = try await ask(computer, Question(tool: ComputerLinkHost.hello), within: Self.helloTimeout)
        return reply.objectValue?["allowsControl"]?.boolValue == true
    }

    public func remove(_ computer: LinkedComputer) async {
        guard gate?.isEnabled != false else { return }
        let computer = known(computer)
        store.remove(computer.id)
        _ = try? await ask(computer, Question(tool: ComputerLinkHost.goodbye), within: Self.helloTimeout)
    }

    private struct Question {
        var tool: String
        var arguments: OrderedJSONObject = [:]
        var request: String?
    }

    private func known(_ computer: LinkedComputer) -> LinkedComputer {
        store.computers.first { $0.id == computer.id } ?? computer
    }

    private func ask(
        _ computer: LinkedComputer, _ question: Question, within limit: Duration
    ) async throws(ComputerLinkError) -> OrderedJSON {
        guard let address = known(computer).url else {
            throw ComputerLinkError(.unreachable, "\(computer.name) has no known address: link it again from there")
        }
        let nonce = RemoteText.randomToken(length: Self.nonceLength)
        var asked: OrderedJSONObject = ["from": .string(store.machineID), "nonce": .string(nonce)]
        asked["tool"] = .string(question.tool)
        asked["url"] = await ownURL().map { .string($0) } ?? .null
        asked["time"] = .integer(Int(Date().timeIntervalSince1970 * 1_000))
        asked["arguments"] = .object(question.arguments)
        asked["request"] = question.request.map { .string($0) }
        let sealed = ComputerLinkBox(secret: computer.secret, purpose: .call)
        let answer = try await post(Post(url: "\(address)/api/computers/call", name: computer.name, sealed: sealed,
                                         link: computer.id, limit: limit), asked)
        guard answer["nonce"]?.stringValue == nonce else {
            throw ComputerLinkError(.refused, "\(computer.name) answered a different call")
        }
        if let error = answer["error"]?.stringValue { throw ComputerLinkError(.refused, "\(computer.name): \(error)") }
        return answer["result"] ?? .object([:])
    }

    private static func mayHaveRun(_ name: String) -> ComputerLinkError {
        ComputerLinkError(.unanswered, "\(name) did not answer in time, so it may have run: "
            + "check with alethe_terminals or alethe_read_terminal there before sending it again")
    }

    private struct Post {
        var url: String
        var name: String
        var sealed: ComputerLinkBox
        var link: String?
        var limit = Patience().attempt
    }

    private func post(_ post: Post, _ asked: OrderedJSONObject) async throws(ComputerLinkError) -> OrderedJSONObject {
        guard let target = URL(string: post.url), let box = try? post.sealed.seal(asked, .request) else {
            throw ComputerLinkError(.invalidLink, "that is not a link from another Alethe")
        }
        var envelope: OrderedJSONObject = ["box": .string(box)]
        envelope["id"] = post.link.map { .string($0) }
        var request = URLRequest(url: target, timeoutInterval: max(0.1, post.limit / .seconds(1)))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(OrderedJSON.object(envelope).compactRendered().utf8)
        guard (request.httpBody?.count ?? 0) <= RemoteLimits.maxBody else {
            throw ComputerLinkError(.refused, "that is too long to send to another computer")
        }
        try checkGate()
        let answer: (status: Int, body: Data)
        do { answer = try await transport(request) } catch {
            throw ComputerLinkError(
                Self.neverConnected.contains((error as? URLError)?.code) ? .unreachable : .unanswered,
                "\(post.name) did not answer: Alethe must be open there, with remote control on"
            )
        }
        guard answer.status == 200 else { throw Self.failure(answer.status, answer.body, name: post.name) }
        guard let text = try? OrderedJSON.parse(answer.body).objectValue?["box"]?.stringValue,
              let opened = post.sealed.open(text, .reply) else {
            throw ComputerLinkError(.refused, "the answer from \(post.name) could not be verified")
        }
        return opened
    }

    static let neverConnected: Set<URLError.Code?> = [
        .cannotConnectToHost, .cannotFindHost, .notConnectedToInternet, .badURL,
    ]

    static func failure(_ status: Int, _ body: Data, name: String) -> ComputerLinkError {
        let said = (try? OrderedJSON.parse(body).objectValue?["error"]?.stringValue) ?? "error \(status)"
        let reasons: [Int: ComputerLinkError.Reason] = [
            401: .expiredLink, 404: .unsupported, 409: .limitReached, 429: .busy,
        ]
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
        let started = ContinuousClock.now
        let limit = Duration.seconds(request.timeoutInterval)
        guard await ComputerLinkReach.reaches(request.url, within: min(limit, ComputerLinkReach.limit)) else {
            throw URLError(.cannotConnectToHost)
        }
        var request = request
        request.timeoutInterval = max(0.1, (limit - (ContinuousClock.now - started)) / .seconds(1))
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
